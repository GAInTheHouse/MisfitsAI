# UX #128 — Photo AI upload choice

Issue: [GAInTheHouse/MisfitsAI#128](https://github.com/GAInTheHouse/MisfitsAI/issues/128). Copy and hierarchy only. Do not merge the two upload endpoints or change extraction behavior.

## Problem

On Wardrobe → Photo AI (`GET /wardrobe`, tab rendered by `app/views/garments/_add_panel.html.erb`), two upload forms sit in one column and look like the same control twice.

Both use the native file control (`class="file-input"`), so the browser shows "Choose Files" / "No file chosen". Both accept JPEG, PNG, WebP, or HEIC at 15 MB each. Both submit with `btn-primary`, so the buttons are the same black pill. The only visible differences are easy to skip: a muted sentence, the labels "Outfit photo" vs "Your photos", and "Analyze photos" (up to 30) vs "Find my clothes" (up to 12).

A first upload is how someone builds a wardrobe. The first form is for pictures of the clothes. The second is for pictures of the person wearing them, and it only works after face photos are saved. Nothing in the labels says that.

The same partial is rendered on onboarding step 2 (Photo tab), so the same confusion is there.

## Root cause

One partial draws both forms, and the copy never names what is in the picture.

`app/views/wardrobe/photo_intakes/_upload_form.html.erb`

- Lines 3–16: intro "Upload outfit photos and we'll pick out each garment…", label "Outfit photo", submit "Analyze photos". Posts to `wardrobe_photo_intakes_path` (`photo[]`).
- Lines 19–34: divider, "Or use photos you already have", label "Your photos", submit "Find my clothes". Posts to `wardrobe_photo_libraries_path` (`photos[]`, id `library_photos`). Shown only when `current_user.profile.face_references` are attached. Otherwise lines 36–42 ask for face photos and link to "Photos of you".

Where it is shown:

- `app/views/wardrobe/photo_intakes/new.html.erb` — Turbo Frame `photo_intake`, lazy-loaded from `app/views/garments/_add_panel.html.erb` (`src: new_wardrobe_photo_intake_path`).
- `app/views/onboarding/_step_2.html.erb` — same partial, with `face_photos_href: "#face_references"`.

The pipelines behind the forms are different and should stay that way:

| Form | Controller | Batch kind | Job | Limit |
| --- | --- | --- | --- | --- |
| Outfit / clothes | `app/controllers/wardrobe/photo_intakes_controller.rb` (`MAX_PHOTOS = 30`) | `photo` | `app/jobs/wardrobe/extract_garments_job.rb` — garments in the photo | 30 |
| Photos of you | `app/controllers/wardrobe/photo_libraries_controller.rb` | `library` | `app/jobs/wardrobe/extract_library_job.rb` (`MAX_PHOTOS = 12`) — clothes worn by the person in saved face photos, once each | 12 |

`#photo_library_form` is nested inside `#photo_intake_form`, so a Capybara `within("#photo_intake_form")` sees both file fields. The native "Choose Files" string is the browser's file control (`app/assets/tailwind/application.css` `.file-input`), not app copy.

## Proposed change

Keep both forms, both actions, both param names, both ids, both limits, and the face-photo gate. Change only the words and which button looks primary.

Recommended path stays first: photos of the clothes, no face photos required.

In `_upload_form.html.erb`:

1. First section. Add a short "Recommended" label. Heading: **Photos of clothes**. Body: pictures of the garments themselves (on a hanger, laid flat, or a product shot); the app picks out each piece to review. File label: **Photos of clothes**. Submit stays `btn-primary`: **Analyze photos of clothes**. Keep the "Up to 30 photos…" hint.
2. Second section. Drop "Or use photos you already have". Heading: **Photos of you wearing clothes**. Body: pictures that show you in the outfit; the app finds you and adds each piece you are wearing once. File label: **Photos of you wearing clothes**. Submit becomes `btn-ghost` (already in `application.css`): **Analyze photos of you wearing clothes**. Keep the "Up to 12 photos…" hint and the existing face-photo branch, including the link text "Photos of you".
3. Use real headings (`h2`) so the two choices are in the accessibility tree, not only muted paragraphs.

Do not replace the native file button. Renaming "Choose Files" means a custom control and is out of scope for this issue.

Do not change controllers, jobs, routes, accept lists, or the 15 MB checks.

## Files to touch

- `app/views/wardrobe/photo_intakes/_upload_form.html.erb` — headings, body copy, labels, button text, second button class `btn-ghost`.
- `features/support/wardrobe_helpers.rb` — `upload_photo` still attaches and submits the clothes form. Update `attach_file` / `click_button` to the new label and button text.
- `spec/requests/wardrobe/photo_intakes_spec.rb` — assert the new headings on `GET /wardrobe/photo_intakes/new`, and that the two form actions and field names are unchanged (`photo[]` vs `photos[]`, `library_photos`, `/wardrobe/photo_libraries`).

No change to `PhotoIntakesController`, `PhotoLibrariesController`, `ExtractGarmentsJob`, or `ExtractLibraryJob`.

## Risks

- `upload_photo` looks up "Outfit photo" and "Analyze photos". Those strings exist only in the partial and that helper. Cucumber photo flows fail until the helper matches the new copy.
- `#photo_library_form` is inside `#photo_intake_form`. The new labels must not be substrings of each other. "Photos of clothes" is not a substring of "Photos of you wearing clothes", and the same is true of the two "Analyze photos of…" buttons. A shorter locator such as "Analyze photos" would match both. Scope `upload_photo` to the first form if a match comes back ambiguous.
- Onboarding step 2 already has a "Photos of you" link for face references (`features/onboarding/onboarding.feature`). Leave that link text alone. The new heading is "Photos of you wearing clothes", which is a different control.
- `btn-ghost` on the second submit makes the recommended path obvious. Both buttons must stay keyboard-focusable and meet contrast on `--panel-strong`.
- Request specs currently assert field names and the 30-photo hint, not the button labels. They should keep passing if param names stay put. Add heading assertions so the copy cannot drift back.
- Long button text wraps on a narrow onboarding column. Check the Photo tab there, not only Wardrobe at 1280px.

## Test plan

- `GET /wardrobe/photo_intakes/new` without face photos: page includes "Photos of clothes" and "Analyze photos of clothes"; the library file field is absent; "Photos of you" still points at the profile face-reference anchor (`data-turbo-frame="_top"`).
- Same request with face photos attached: page includes "Photos of you wearing clothes", `id="library_photos"`, `name="photos[]"`, and `action="/wardrobe/photo_libraries"`. First form still posts `photo[]` to `/wardrobe/photo_intakes`.
- Existing upload specs still create a `kind: "photo"` batch and enqueue `ExtractGarmentsJob`, and a library upload still enqueues `ExtractLibraryJob` with the 12-photo cap. No job or validation edits.
- Cucumber: `upload_photo` attaches the clothes field and clicks "Analyze photos of clothes", then waits for the batch card or the alert inside `#photo_intake_form`.
- Browser, Wardrobe, Photo AI, 1280px: recommended clothes section first with a black button; wearing-clothes section second with an outline button; hints still say 30 vs 12 and the same file types. Repeat on the onboarding Photo tab. Confirm the face-photo prompt when no face references exist.
