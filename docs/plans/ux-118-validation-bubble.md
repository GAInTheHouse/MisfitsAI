# UX-118: Validation messages sit on the wrong control

Issue: [GAInTheHouse/MisfitsAI#118](https://github.com/GAInTheHouse/MisfitsAI/issues/118). Wardrobe at 1280px. Describe item → Manual, and Photo AI.

## Problem

Empty submit on the manual add form and on Photo AI uses the browser's native validation bubble. The bubble is not attached to the control it describes.

- Manual: focus moves to Name and Chrome shows "Please fill out this field." The name box is clipped at the top edge of the viewport. The bubble hangs under the name hint, in the gap above Color.
- Photo AI: "Please select one or more files" points at the hint "Up to 30 photos…", to the right of Analyze photos, not at Choose Files.
- The copy is the browser's generic string. It does not name the field.

The receipt form does not do this. An empty submit shows "Paste receipt text or choose a file" in the form, in the right place.

## Root cause

Both broken controls opt into native constraint validation with `required: true`:

- `app/views/garments/_form.html.erb` — `f.text_field :name, required: true`
- `app/views/wardrobe/photo_intakes/_upload_form.html.erb` — outfit `f.file_field :photo, required: true`, and the library `file_field_tag "photos[]", required: true` (Find my clothes is the same control)

The receipt file field in `app/views/wardrobe/receipts/_upload_form.html.erb` has no `required`. Submit is allowed. `Wardrobe::ReceiptsController::NOTHING` ("Paste receipt text or choose a file") is rendered as `<p role="alert">` in that partial. The message is a normal element, so it cannot drift away from the form.

Native validation runs before the `submit` event. On Photo AI, `app/javascript/controllers/shared/file_upload_controller.js` only calls `preventDefault` inside that event, then posts with XHR. An empty file never gets there, so the server string `Wardrobe::PhotoIntakesController::MISSING` ("Choose a photo to upload") never shows in Chrome. The library string `Wardrobe::PhotoLibrariesController::EMPTY` ("Choose photos to upload") is the same. The manual form's "Name can't be blank" is the same kind of miss: `features/wardrobe/manual_add.feature` sees it because rack-test ignores HTML5 validation. A real browser blocks the post, so the error list at the top of `garments/_form.html.erb` never renders.

The bubble is a browser popup, not a node in the form. On invalid submit Chrome focuses the control and scrolls it to the start of the viewport. That is why the name box is clipped at the top edge. The popup is painted from the anchor it computed for the control and does not stay on the visible box, so it is left in the gap above Color after that scroll.

The file bubble is anchored to the file input's border box (the `::-webkit-file-upload-button` margin box), not to the painted Choose Files button. `.file-input` is `display: block; width: 100%`. In `app/assets/tailwind/application.css`, both `::file-selector-button` and `::-webkit-file-upload-button` set `margin-right: 0.75rem`. Tailwind's preflight also sets `::file-selector-button { margin-inline-end: 4px }`. The arrow lands on the bottom edge of that full-width control, which is the hint line, and the bubble body sits to the right of the left-aligned Analyze photos button.

### CSS transform / overflow audit

No ancestor of these fields sets `transform`, `filter`, `perspective`, `contain`, or non-visible `overflow`. Do not "fix" the bubble by changing the rules below. They are not the containing block for these inputs, and a new transform or overflow on an ancestor would make a native bubble worse.

| Rule | Where | Why it does not detach these bubbles |
| --- | --- | --- |
| `.atmosphere { position: fixed; overflow: hidden }` and `.atmosphere span { filter: blur(80px) }` | `app/assets/tailwind/application.css` | Sibling of the page column. In `app/views/layouts/application.html.erb` the atmosphere div comes before `div.relative.z-10`, which is the ancestor of the forms. `filter` and `overflow` on a sibling do not create a containing block for the inputs. |
| `label:has(input:checked) .swatch { transform: scale(1.06) }` | same file | Profile swatches only. Not in the add or photo forms. |
| `.sr-only { position: absolute; overflow: hidden; clip-path: inset(50%) }` | Tailwind preflight, used by category radios in `app/views/shared/_pill_group.html.erb` | Those radios are not ancestors of the name field. `clip-path` / `overflow` contain only their own descendants. |

The nearest positioned ancestor is `div.relative.z-10` in the layout (`position: relative` only). Relative positioning does not trap a fixed popup.

## Proposed change

Stop the native popup. Show the app's own sentence in the field stack, then bring that control into view without pinning it to the top edge.

1. Remove `required: true` from the name field and from both photo file fields. Do not add `novalidate` elsewhere, and do not change Devise forms. With `required` gone, these forms have no other native constraint that would open a bubble (`accept` does not block submit; the name field has no `maxlength` on purpose).
2. Manual form: when `garment.errors[:name]` is present, render that message in the name `space-y-1` stack, directly under the input, using the receipt alert (`role="alert"`, error border and color). Set `aria-invalid="true"` on the input and point `aria-describedby` at both the alert and `garment_name_hint`. Omit the name message from the summary list at the top of the form so it appears once. Leave other errors (for example "Category can't be blank") in that list. Keep the Rails sentence "Name can't be blank" so the existing Cucumber step still matches.
3. Photo forms: keep `MISSING` and `EMPTY`. Render the alert inside the form that failed, under that file input, not once above both forms. `PhotoIntakesController#render_new_error` and `PhotoLibrariesController#render_error` both render the photo panel; pass a local that says which form failed so a library error is not painted on Outfit photo.
4. After the error markup is in the page (Turbo stream replace of `#manual_garment_form`, or the photo frame swap in `file_upload_controller.js`, which already treats a 422 as a frame replace), scroll the invalid control with `scrollIntoView({ block: "center", inline: "nearest" })`. Give it `scroll-margin-top` so a later sticky header cannot cover it. Do not use the browser's block-start alignment; that is what clips Name at the top edge today. A small Stimulus connect on the replaced fragment is enough. Focus the control after the scroll.
5. Leave `.atmosphere`, the swatch `transform`, and the file-button margin alone. Restyling the button would not name the field or keep the message in the document.

Empty photo submit will then hit the existing XHR: `preventDefault`, post, 422, frame replace, alert under the file input, scroll. Empty manual submit will hit the existing invalid branch in `GarmentsController#create` and replace the form partial.

## Files to touch

- `app/views/garments/_form.html.erb` — drop `required`, field-level name alert, `aria-invalid` / `aria-describedby`
- `app/views/wardrobe/photo_intakes/_upload_form.html.erb` — drop both `required`s, alert under the file field that failed
- `app/controllers/wardrobe/photo_intakes_controller.rb` and `app/controllers/wardrobe/photo_libraries_controller.rb` — tell the partial which form failed (strings stay as they are)
- One small Stimulus controller (or a connect hook shared by the form fragment) for the centered scroll and focus
- Specs/features only if a new example is added for "no native bubble, message next to the control"

Do not change `app/views/wardrobe/receipts/_upload_form.html.erb`, `app/assets/tailwind/application.css`, or the layout.

## Risks

- Removing `required` is what lets the request through. Model and upload checks already reject a blank name and a missing file. No-JS submits should show the same alerts.
- The photo XHR disables the submit button before the response. A 422 replaces the whole frame, so the new button is enabled again. Confirm an empty submit does not leave Analyze photos disabled.
- One shared `@error` above both photo forms would attach a library failure to Outfit photo. The new local has to distinguish them.
- Duplicating "Name can't be blank" in the top list and beside the field would put two copies on screen. Keep one.
- `autofocus` alone would repeat the clip, because the browser still scrolls to block start. The centered `scrollIntoView` is the part that avoids that.
- Other `required` fields (sign-in, registration) are out of scope. They are not on this card.

## Test plan

- At 1280px, Wardrobe → Describe item → Manual. Leave Name empty. Add to wardrobe. There is no "Please fill out this field" bubble. "Name can't be blank" sits under Name. The name box is fully on screen, not clipped at the top. The gap above Color is empty of that message.
- Name of 81 characters still shows "Name is too long (maximum is 80 characters)" and does not open a bubble. A missing category still shows "Category can't be blank". A valid name still adds the garment.
- Photo AI, no file, Analyze photos. There is no "Please select one or more files" bubble. "Choose a photo to upload" sits under Outfit photo, and that control is in view. The hint "Up to 30 photos…" is not the thing the message points at.
- With face photos saved: library form, no file, Find my clothes. "Choose photos to upload" sits under Your photos, not under Outfit photo.
- Receipt, empty submit: still "Paste receipt text or choose a file" in that form, and no new bubble.
- Keyboard: the invalid control is focused, and the alert is exposed (`role="alert"`, `aria-invalid`, `aria-describedby`).
- No-JS: both posts return the same sentences.
- Cucumber `A name is required` still passes. Photo request spec still finds "Choose a photo to upload". Add one browser check (Cuprite) that `validationMessage` is empty and the alert is next to the control.
