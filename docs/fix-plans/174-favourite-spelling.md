# 174 — Style step mixes Favourite and Color

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/174

## Problem

Onboarding step 2 of 6 (“Your style”) shows three headings on one screen: “Your aesthetic”, “Color palette”, and “Favourite brands”. The brand heading is the only user-facing British spelling in the product UI. The same screen, and the rest of the visible copy, uses American “Color” and “Favorite”.

The stored step index is 0-based. `onboarding_step == 1` renders `app/views/onboarding/_step_1.html.erb`, and `app/views/onboarding/show.html.erb` line 12 prints that as “Step <%= @step + 1 %> of 6”.

## Root cause

The heading is a literal string, not a locale lookup. `config/locales/en.yml` only defines `en.hello`, and the app does not set a British locale.

- `app/views/onboarding/_step_1.html.erb:36` — `<p class="text-sm font-medium mb-3">Favourite brands</p>`
- `app/views/onboarding/_step_1.html.erb:21` — the heading directly above it is already “Color palette”

American “Color” / “Favorite” on the surfaces the issue names, plus the profile copy that uses the same words:

- Search: `app/views/wardrobe/searches/_form.html.erb:36` (`f.label :color`, which Rails humanizes to “Color” under the default `:en` locale) and `:38` (`include_blank: "Any color"`).
- Receipt review: `app/views/wardrobe/receipts/_row.html.erb:34` — label text `"Color"`.
- Manual garment form: `app/views/garments/_form.html.erb:29` — `f.label :color_primary, "Color"`.
- Profile style: `app/views/profiles/_style.html.erb:40` “Color tone”, `:54` “Favorite colors”, `:69` “Avoided colors”.
- Avatar preferences: `app/views/profiles/_avatar_prefs.html.erb:23` “Hair color”.
- Onboarding wardrobe review placeholders: `app/views/onboarding/_step_3.html.erb:43` and `:69` — `placeholder="Color"`.

Search for user-facing `customise` / `customize` found none. The only user-facing `Favourite` is the heading on line 36. The product is American in the UI, so the style step should say “Favorite brands”. Do not flip the product to British spelling.

## Proposed fix

In `app/views/onboarding/_step_1.html.erb`, change the heading text from `Favourite brands` to `Favorite brands`. Leave the surrounding markup, the checkbox `name`/`value` attributes, and the brand list alone. “Color palette” on line 21 stays as it is.

## Files

- `app/views/onboarding/_step_1.html.erb` — line 36 only.
- `spec/requests/onboarding/steps_spec.rb` — add the regression example described under Tests.

No locale file, no controller, no model.

## Tests

Nothing asserts the brand heading today. `features/onboarding/onboarding.feature` (“Refreshing resumes at the same step”) only checks “Your style”. A string change will not fail an existing example, so add one.

In `spec/requests/onboarding/steps_spec.rb`, with `onboarding_step` set to `1`, `GET /onboarding` and expect:

- `response.body` includes `Favorite brands`
- `response.body` includes `Color palette`
- `response.body` does not include `Favourite`

That locks the two headings on the same step to one spelling. Cucumber does not need a new scenario.

## Risks

Copy-only. Brand checkbox values and `user_profile[brands]` are unchanged, so saved profiles and the step 1 update path are unaffected.

The new request example must set `onboarding_step` to `1` (the “Your style” partial). Step `2` is the closet step and will not contain this heading.

## Out of scope

- Rewriting the rest of the UI to British spelling. The visible labels above are the American baseline this heading should match.
- Avatar prompt copy that says “colour” (`app/services/avatars/prompt_builder.rb:61`, `:80`, `:84` and `app/services/avatars/prompts.rb:11`, `:18`, `:30`). Those strings go to the image model and are asserted in `spec/services/avatars/prompt_builder_spec.rb`. They are not shown on the style step.
- The libvips `colourspace` method name, and “colour” in comments, scripts, and handoff docs.
- The profile swatch key `"grey"` in `app/views/profiles/_style.html.erb:7`, which `humanize`s into a tooltip. The labels around it already say “Favorite colors” and “Color tone”.
- Any `customise` pass. That word does not appear in user-facing copy.
