# 159 — Show onboarding style choices on Profile

Issue: [UX][P2] Style choices from onboarding never show up on Profile (`#159`).

## Problem

Onboarding step “Your style” asks for aesthetic, color palette, and favourite brands, saves them on the profile, then never shows them again. Profile lists gender, birthday, measurements, skin tone, color tone, favorite colors, avoided colors, and sizes. It has no control for aesthetics, palette, or brands.

After onboarding finishes, those screens do not reopen (`Onboarding::StepsController#show` and `#update` redirect to the wardrobe when `onboarding_completed_at` is set; `User#onboarding_complete?` at `app/models/user.rb` lines 33–35). Profile is the only place left to review or correct a mistake.

The UI label “Step 2 of 6” is controller step `1`. `app/views/onboarding/show.html.erb` line 12 prints `@step + 1`, and step `1` renders `onboarding/_step_1` (“Your style”).

## Root cause

The three answers are already columns on `user_profiles` (`db/schema.rb` lines 426–428; created in `db/migrate/20261019230001_create_user_profiles.rb` lines 17–19):

- `aesthetics` (text array) — option keys such as `casual`, `minimalist`
- `style_color_tones` (text array) — palette keys such as `neutrals`
- `brands` (text array) — display names such as `Levi's`, `Uniqlo`

There is no `favorite_brands` column.

**Save path (onboarding step 1).** `Onboarding::StepsController#handle_step_1` (`app/controllers/onboarding/steps_controller.rb` lines 53–57) assigns `step1_params` and saves the profile. `step1_params` (lines 161–165) permits `aesthetics: []`, `style_color_tones: []`, and `brands: []`.

The form is `app/views/onboarding/_step_1.html.erb`:

- Aesthetics, lines 5–17, from `Options.fetch(:aesthetics)` (`config/options.yml` lines 55–61). Checkbox value is the option `key`.
- Color palette, lines 20–32, from `Options.fetch(:style_color_tones)` (`config/options.yml` lines 63–68). Checkbox value is the option `key`.
- Favourite brands, lines 35–66. Featured pills come from `Options.fetch(:featured_brands)` (lines 70–90). “Show all brands” lists `Options.fetch(:search_brands)` (line 192 onward), skipping names already in the featured list, filtered by the `shared--filter-list` Stimulus controller. Checkbox value is the brand display string. Checked state is `profile.brands`.

**Profile never renders or permits them.** `app/views/profiles/show.html.erb` lines 12–18 render the Style frame (`profiles/_style`) and, separately, the Sizes frame. `app/views/profiles/_style.html.erb` lines 23–81 edits only:

- `skin_tone` (lines 23–37)
- `color_tone` (lines 39–51) — warm / cool / neutral
- `favorite_colors` (lines 53–66)
- `avoided_colors` (lines 68–81)

`ProfilesController#permitted_params_for` for `"style"` (`app/controllers/profiles_controller.rb` lines 55–56) permits `:skin_tone`, `:color_tone`, `favorite_colors: []`, and `avoided_colors: []`. A patched aesthetic, palette, or brand list would be stripped.

`color_tone` and `style_color_tones` are different fields. Profile “Color tone” is undertone (`warm`, `cool`, `neutral`). Onboarding “Color palette” is `style_color_tones` (`neutrals`, `warm`, `cool`, `bold`, `all`). Sizes stay on the Sizes card (`profiles/_sizes`).

Nothing else reads the three columns. `Profiles::Context` (`app/services/profiles.rb` lines 4–8 and 19–34) omits them, so the planner never sees the onboarding answers.

**`favorite_brands` vs `brands` is a real mismatch.** `Shopping::GapAnalyzer#filter_and_rank_options` (`app/services/shopping/gap_analyzer.rb` lines 84–98) sorts product options with `favorite_brands`. That method (lines 117–118) is:

```ruby
Array(@profile&.try(:favorite_brands)).map { |b| b.to_s.downcase }
```

`UserProfile` has no `favorite_brands` method or column, so `try` returns `nil` and the brand list is always empty. Saved `brands` never change recommendation order. Catalog brand strings (`app/services/shopping/catalog.rb`, for example `"Uniqlo"`, `"Zara"`) already match the onboarding display names once both sides are downcased. No rename or backfill is required. Point the reader at `brands`.

## Proposed fix

Keep one Style form and one `section=style` save. Add the three onboarding groups to that form, filled from the columns above, and permit them on update.

1. Extract the three groups from `app/views/onboarding/_step_1.html.erb` into `app/views/shared/_style_choices.html.erb`. The partial takes the profile and an optional dirty-tracking flag.
   - Same option sources: `Options.fetch(:aesthetics)`, `:style_color_tones`, `:featured_brands`, `:search_brands`.
   - Same checkbox names: `user_profile[aesthetics][]`, `user_profile[style_color_tones][]`, `user_profile[brands][]`.
   - Same checked checks: aesthetic and palette keys; brand display strings.
   - Same labels the onboarding screen uses: “Your aesthetic”, “Color palette”, “Favourite brands”. Leave the existing “Color tone” radios in place.
   - Keep the featured pills plus the `<details>` list and `data-controller="shared--filter-list"`. Above that disclosure, print the saved brand names so a brand that exists only under “Show all brands” is visible while the list is closed. Levi’s and Uniqlo are featured (`config/options.yml` lines 76 and 81), so the reported account already shows as checked pills.
   - When the partial is rendered from Profile, each input gets `data-action="change->shared--dirty-form#changed"` so the existing Save / Discard bar appears. Onboarding leaves that action off. The filter controller stays on the brands wrapper; dirty tracking stays on the profile `<form>`.

2. `onboarding/_step_1.html.erb` keeps its heading, intro, Back, and Continue, and renders the shared partial inside the current form.

3. `profiles/_style.html.erb` renders the same partial after the avoided-colors block and before the save bar (lines 82–87). Skin tone, color tone, favorite colors, avoided colors, and sizes stay as they are. One Save writes the old style fields and the three new arrays together, and the existing turbo frame `profile_style` refreshes.

4. Extend the `"style"` branch in `ProfilesController#permitted_params_for` with `aesthetics: []`, `style_color_tones: []`, and `brands: []`.

   Rails omits a checkbox array when every box is unchecked, so a missing key would leave the previous values in place. After permit, set each of those three keys to `[]` when it is absent. That lets someone clear aesthetics, palette, or brands and save. Leave `favorite_colors` and `avoided_colors` on their current permit behavior.

5. In `Shopping::GapAnalyzer#favorite_brands`, read `@profile&.brands` (still downcased) so a saved brand sorts ahead of a non-matching brand. Keep the current sort key (`brand_match`, then `color_match`, then `price_cents`) and the score weights unchanged.

No migration. Do not add inclusion validations in this change. Onboarding already stores whatever those params contain, and a later edit to `options.yml` should not block an unrelated Profile save.

## Files

- `app/views/shared/_style_choices.html.erb` — new shared aesthetic, palette, and brand fields.
- `app/views/onboarding/_step_1.html.erb` — render the partial; keep the step chrome.
- `app/views/profiles/_style.html.erb` — render the partial inside the Style form.
- `app/controllers/profiles_controller.rb` — permit the three arrays and coerce a missing key to `[]`.
- `app/services/shopping/gap_analyzer.rb` — read `brands`.
- `spec/requests/profile_style_choices_spec.rb` — new request coverage, same shape as `spec/requests/profile_sizes_spec.rb`.
- `spec/services/shopping/gap_analyzer_spec.rb` — brand ordering example.

`config/options.yml`, the schema, and the onboarding strong params stay as they are.

## Tests

Request spec, signed-in onboarded user, Turbo Stream patch to `profile_path` with `section: "style"` (see `spec/requests/profile_sizes_spec.rb`):

- Seed `aesthetics: %w[casual minimalist]`, `style_color_tones: %w[neutrals]`, `brands: ["Levi's", "Uniqlo"]`. `GET /profile` shows Casual, Minimalist, and Neutrals, with those two brand inputs checked. The page still shows the existing skin-tone and favorite-color controls.
- `PATCH` with those three arrays plus an existing style field (for example `skin_tone`) persists all of them. The response updates `profile_style` (`turbo-stream action="update"`, and it does not `replace` the frame) and includes “Saved”.
- `PATCH` the style section with the three array keys omitted and expect `[]` on reload, while a previously saved `skin_tone` remains.
- `PATCH` a color as both favorite and avoided still returns “A color can't be both favorite and avoided” and does not write the new arrays from that failed save.

Gap analyzer spec (`spec/services/shopping/gap_analyzer_spec.rb`):

- Male profile (`gender: "male"` so the men’s Uniqlo blazer stays in the set) and an empty wardrobe. With `brands: ["Zara"]`, the `black_blazer` options list Zara before Uniqlo. Zara is `11900` cents and Uniqlo is `7990` (`app/services/shopping/catalog.rb` lines 41–59), so price alone would put Uniqlo first.
- With `brands` left empty, Uniqlo stays ahead of Zara. That is the behavior of today’s `favorite_brands` read.

## Risks

- Clearing all boxes depends on the absent-key coercion. Forgetting it means “uncheck everything and Save” appears to succeed and leaves the old arrays.
- A long brand list on Profile. The disclosure and the selected-name line are what keep the Style card usable and make non-featured selections visible.
- Dirty-form actions on the shared inputs must be Profile-only. Adding them on the onboarding form would look for a controller that is not on that form.
- `GapAnalyzer` brand match is exact after downcase. `"Levi's"` matches a catalog brand of the same spelling. It will not match a shortened or differently punctuated catalog name. Several catalog brands (Veja, COS, Quince) are outside `featured_brands` and `search_brands`, so they never become a favorite from this picker.
- Gender filtering still runs before the brand sort. A favorite brand whose options are all the other gender will not appear.

## Out of scope

- Reopening onboarding after it is complete.
- Feeding `aesthetics` or `style_color_tones` into `Profiles::Context`, the planner, or gap scoring. Catalog option `"styles"` arrays are a separate vocabulary from profile aesthetic keys.
- Changing gap score weights, color scoring, or the option limit of 4.
- Renaming `brands`, adding a `favorite_brands` column, or backfilling.
- Inclusion validations, and changing how `favorite_colors` / `avoided_colors` clear.
- Moving sizes into the Style card, or editing skin tone, measurements, or avatar preferences as part of this issue.
