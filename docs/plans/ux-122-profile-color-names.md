# UX-122: Name the profile color swatches

GitHub issue: [GAInTheHouse/MisfitsAI#122](https://github.com/GAInTheHouse/MisfitsAI/issues/122)

Profile → Style, Favorite colors and Avoided colors. Reported at 1280px.

## Problem

Each row is twelve unlabeled dots. Nothing on screen says Black, White, or Navy. Keyboard and screen-reader users get the checkbox `name`, `user_profile[favorite_colors][]` (and the same for avoided colors), instead of the color. The white dot is `#F5F5F0` (`rgb(245, 245, 240)`) on a page background of `--bg` `#f2f2f0` (`rgb(242, 242, 240)`), with only the shared light gray swatch border, so it is easy to miss.

Skin tone, directly above, already shows a caption under each dot (Very Light, Light, Medium, and so on). Color tone uses visible pill text. Favorite and avoided colors do not.

## Root cause

All of this is presentation. Stored values, the model, and the controller are fine.

`app/views/profiles/_style.html.erb`

- `color_swatches` (lines 6–11) is `[key, hex]` only. Skin tones (lines 1–5) are `[key, label, hex]`.
- Skin-tone labels (lines 26–34) are `w-14`, put the swatch in a span with `mb-1`, and render `<%= label %>` as text inside the `<label>`. That text is the visible caption and the accessible name.
- Favorite colors (lines 53–65) and avoided colors (lines 68–80) copy the dot but omit the caption. Each control is an `sr-only` checkbox inside a `w-10` label whose only child content is an empty swatch span. With no label text, `aria-label`, or `title` on the input, the accessible name falls through to the control’s `name`: `user_profile[favorite_colors][]` or `user_profile[avoided_colors][]`.
- A `title` does exist on the label (`"#{key.humanize} (favorite)"` / `"(avoided)"`). That is a delayed hover tooltip on the label, not visible text, and it is not the input’s accessible name. Cucumber finds swatches with those titles (`features/step_definitions/profile_steps.rb`, lines 84–114).
- The row headings (“Favorite colors”, “Avoided colors”) are `<label>` elements with no `for` and no wrapped control (lines 54 and 69), so they do not name the checkboxes. The same twelve words will appear in both rows once captions exist.

`app/assets/tailwind/application.css`

- `:root` sets `--bg: #f2f2f0` (line 13) and `--line: #d9d9d4` (line 17). Body background is `var(--bg)` (lines 31–34).
- `.swatch` sets `border-color: var(--line)` (lines 93–95). Every color dot, including white `#F5F5F0`, uses that border. `#d9d9d4` is `rgb(217, 217, 212)`, the light gray ring in the report.
- There is no `.card` rule in the stylesheets, so the dots sit on the page background. Checked and focus styles (`label:has(input:checked) .swatch` and `label:has(input:focus-visible) .swatch`, lines 97–106) are fine and should stay. Checked border is `--accent` `#1b1b19` (`rgb(27, 27, 25)`), which the existing Cucumber steps already assert.

No other view renders this partial. `app/views/profiles/show.html.erb` (lines 12–14) is the only caller, inside `turbo_frame_tag "profile_style"`.

## Proposed change

Match the skin-tone pattern: dot, then the color name, inside the same label. Do not add a visually hidden label as a substitute for the caption.

1. In `app/views/profiles/_style.html.erb`, give `color_swatches` the skin-tone shape `[key, label, hex]` with the current keys and hex values. Labels: Black, White, Grey, Navy, Blue, Green, Olive, Brown, Beige, Red, Pink, Yellow. Keep the stored key `grey` (not `gray`).
2. Render each favorite and avoided swatch like a skin-tone swatch:
   - Label classes: `cursor-pointer text-xs text-center w-14` (replace `w-10`, which is too narrow for “Yellow”).
   - Keep the existing `title` strings exactly: `"#{label} (favorite)"` and `"#{label} (avoided)"`. Steps locate `label[title='Blue (favorite)']` and must keep doing so. Do not switch the title to the bare color name; both rows would then share `title="Blue"`.
   - Keep the checkbox `name`, `value`, `class="sr-only"`, checked state, and `data-action`.
   - Swatch span: add `mb-1`, same as skin tone. Keep `w-7 h-7` so twelve dots still fit the profile column.
   - After the span, print the label. That text becomes the visible name and the accessible name (Black, White, Navy), which is what the issue asks for.
3. Give the white swatch a darker border without changing `.swatch` for every color. Add a modifier after `.swatch` in `app/assets/tailwind/application.css`, for example `.swatch-contrast { border-color: var(--muted); }` (`--muted` is `#6f706b`). Apply it only when the key is `white`. `--line-strong` (`#c4c5be`) is still too close to `#F5F5F0`. The checked rule `label:has(input:checked) .swatch` is more specific, so a selected white dot still uses the accent ring.
4. Wrap each color row in a `fieldset` (`border-0 p-0 min-w-0`) whose `legend` is “Favorite colors” or “Avoided colors”, replacing the unassociated `<label>` headings. Captions stay the color name only. The legend gives assistive tech the group, so the two controls named Blue are not identical. Skin tone does not need this; its six captions are already unique. Reset the browser’s default fieldset border so the card layout does not grow a box.

Do not change checkbox values, `UserProfile`, `ProfilesController`, or recommendation code.

## Files to touch

- `app/views/profiles/_style.html.erb` — labels on the swatch data, captions, white modifier class, fieldset/legend.
- `app/assets/tailwind/application.css` — `.swatch-contrast` only. Leave `.swatch` and the checked/focus rules as they are.
- `features/profile/profile.feature` — one scenario under the style section: visible names in both rows, and the unchecked white border.
- `features/step_definitions/profile_steps.rb` — steps for that scenario. Do not rewrite the existing `label[title='… (favorite)']` / `(avoided)` finders.

No migration, model, or controller change.

## Risks

- Changing or dropping the `title` suffix breaks `features/step_definitions/profile_steps.rb` (favorite and avoided click/highlight steps) and the `@javascript` scenario in `features/profile/profile.feature` (lines 120–135). Those steps also expect an unselected border of `rgb(217, 217, 212)` and a selected border of `rgb(27, 27, 25)`. A white-only modifier must not apply to Blue, Green, or Red.
- Twelve `w-14` captions plus `gap-2` are about 760px. The profile main column is `max-w-5xl` with `px-4` (`app/views/layouts/application.html.erb`), so at 1280px they still fit one row. `flex-wrap` is already on the row; narrower widths wrap. Confirm captions do not overflow the card.
- A fieldset’s default border and min-width can blow out the card. Zero the border and set `min-w-0`.
- Both rows will show the same words. The legend has to carry Favorite vs Avoided. Do not put “(favorite)” in the visible caption; the issue wants the name itself on screen and as the accessible name.
- `title` may still be announced as a description (“Blue, Blue (favorite)”). That is acceptable. Removing the title is not, because of the Cucumber selectors above.
- Beige `#D4B896` is lighter than the other dots but was not part of this report. Leave it on the shared border.

## Test plan

- Cucumber, existing: `Swatches highlight immediately on click before saving` still passes with no step changes (Medium/Dark skin tone, Blue/Green favorite, Red avoided).
- Cucumber, new, on `/profile` inside `#profile_style`:
  - Favorite colors and Avoided colors each show Black, White, Grey, Navy, Blue, Green, Olive, Brown, Beige, Red, Pink, and Yellow as text under the dot.
  - The unchecked white swatch’s computed `borderColor` is `rgb(111, 112, 107)` (`--muted`), not `rgb(217, 217, 212)`.
  - Checking White still highlights with `rgb(27, 27, 25)` and posts `white`, not a display string.
- Manual, 1280px, Style section: white is a visible ring on the gray page; other dots keep the light border. Tab to White and Black in both rows. The accessibility name is the color, not `user_profile[favorite_colors][]` or `user_profile[avoided_colors][]`, and the group name distinguishes the two rows.
- Manual, narrow width: captions wrap inside the card, Save / Discard still appear after a change, and a reload keeps the saved colors checked.
- Saving a favorite and an avoided color still round-trips the existing lowercase keys. No new validation.
