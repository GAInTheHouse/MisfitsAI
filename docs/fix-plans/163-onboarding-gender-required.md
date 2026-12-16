# 163 — Require “I dress for” on onboarding

Issue: [UX][P2] Onboarding continues with no answer for “I dress for” (`#163`).

Fix plan only. Require one selection. Do not leave the question optional.

## Problem

Onboarding step 1 of 6, “Tell us about you”, asks “I dress for” (Women’s, Men’s, Non-binary) and does not mark it optional. Birthday and measurements are the fields that say optional. Continue still accepts a blank answer and opens “Your style” with no gender saved.

The UI label “Step 1 of 6” is controller step `0`. `app/views/onboarding/show.html.erb` line 12 prints `@step + 1`, and step `0` renders `onboarding/_step_0`.

Shop later maps only `female` → `women` and `male` → `men`. A blank gender maps to nothing, so product options are not limited to men or women. Recommendations likewise do not drop the opposite gender.

## Root cause

The label is required in appearance only. The radios are not required, and a nil gender is a valid profile, so `handle_step_0` saves and advances.

**The step does not say the choice can be skipped, and the inputs do not require one.** `app/views/onboarding/_step_0.html.erb`:

- Line 10: `<label>I dress for</label>`. No “(optional)” and no “(required)”.
- Lines 12–18: radios named `user_profile[gender]` with values `female`, `male`, and `other`, labeled Women’s, Men’s, and Non-binary. No `required` attribute.
- Lines 20–22: an existing gender error line, `profile.errors[:gender].first`. It stays empty on this path because validation does not fail.
- Line 26: `Birthday` with `(optional)`.
- Line 35: `+ Add measurements (optional)`.
- Line 59: Continue submits the form.

An unselected radio is omitted from the post. `step0_params` (`app/controllers/onboarding/steps_controller.rb` lines 155–159) permits `:gender` and `:birthday`. A missing `user_profile` key is rescued into `{}`. Assigning those params does not set `gender`, so it stays `nil`. An empty birthday is ignored by `UserProfile#birthday_format_valid` (`app/models/user_profile.rb` lines 71–73).

**Nil is allowed.** `UserProfile::GENDERS` is `%w[female male other]` (line 12). Line 26:

```ruby
validates :gender, inclusion: { in: GENDERS }, allow_nil: true
```

`allow_nil: true` makes `nil` valid. A blank string would fail inclusion (“is not included in the list”); the form never sends one.

**Valid means advance.** `Onboarding::StepsController#handle_step_0` (lines 37–50) assigns `step0_params`, and when `profile.valid?` it `save!`s, writes any present measurements (lines 42–45), and `advance_to(1)`. The failure branch (lines 47–49) re-renders step 0. A nil gender never takes that branch.

`spec/requests/onboarding/steps_spec.rb` lines 21–27 lock this in: a step 0 patch with no `user_profile` and only `height_cm` redirects, sets `onboarding_step` to 1, and saves the measurement. `features/step_definitions/onboarding_steps.rb` lines 28–31 (“I continue through step 0”) click Continue with no gender selected.

Profiles are created with no gender. `User#after_create` (line 20) calls `ensure_profile!` (lines 43–45), which `create_profile!`s an empty row. That is why inclusion allows nil: account creation does not know the answer yet.

**Downstream, blank matches “no mapping”.** `Shopping::GapAnalyzer#mapped_gender` (`app/services/shopping/gap_analyzer.rb` lines 101–107) returns `"women"` for `"female"`, `"men"` for `"male"`, and `nil` for anything else, including a blank gender and `"other"`. `filter_and_rank_options` (lines 84–92) keeps an option when `target_gender` is nil, so a blank gender does not filter the catalog to men or women. `Planner::RecommendationEngine#apply_gender_filter` (lines 213–221) returns the garment pool unchanged when gender is nil, so it does not reject men’s or women’s pieces. `Avatars::PromptBuilder` has a `nil` subject line and gender clause (lines 11 and 18) for the same empty value.

## Proposed fix

Require a selection before Continue. Birthday and measurements stay optional. Stored values stay `female`, `male`, and `other`.

1. Keep the inclusion validation and `allow_nil: true` on line 26. Add a context validation that runs only for this step:

   ```ruby
   validate :gender_selected_for_onboarding, on: :onboarding

   def gender_selected_for_onboarding
     return if gender.present?

     errors.add(:gender, "Choose Women's, Men's, or Non-binary")
   end
   ```

   `gender.present?` covers the real case (`nil`). Women’s, Men’s, and Non-binary all count. Do not replace this with `presence: true` or drop `allow_nil`. `save` / `create_profile!` validate in the `:create` or `:update` context, not `:onboarding`, so an unconditional presence check fails signup in `ensure_profile!`. A value outside `GENDERS` still fails the existing inclusion check.

2. In `handle_step_0`, gate on `profile.valid?(:onboarding)` instead of `profile.valid?`. `valid?(:onboarding)` runs the new check and the existing ones (birthday format still blocks). On success, `save!` and `advance_to(1)` stay as they are. On failure, keep the current re-render (`@profile = profile`, `render_step(0)`). Do not save the profile or the measurements when the check fails. Those writes sit inside the success branch today (lines 41–46).

   Checking `valid?` or only `save!` leaves the bug in place. The onboarding context is not the context `save!` uses.

3. In `_step_0.html.erb`, mark the question required, using the same muted treatment as “(optional)” on birthday (line 26):

   ```erb
   I dress for <span class="text-[var(--muted)] font-normal">(required)</span>
   ```

   Add `required` on each `user_profile[gender]` radio (lines 14–15) so the browser asks for one choice before submit. Leave the error paragraph at lines 20–22. It already prints `profile.errors[:gender].first`, which will be `Choose Women's, Men's, or Non-binary`.

   The summary at lines 5–7 uses `full_messages`, so the banner will read `Gender Choose Women's, Men's, or Non-binary`. That is the same prefix birthday already gets (`Birthday Use YYYY-MM-DD format`). Leave the banner as it is.

4. Revise the privacy bullet that still calls gender optional. `app/views/pages/privacy.html.erb` line 74: “Optional profile info: birthday and gender if you choose to enter them in-app.” Keep birthday optional. Say that onboarding asks for gender (Women’s, Men’s, or Non-binary). Leave the Google sentence at line 94 (“We do not request access to your birthday or gender from Google”).

## Files

Change:

- `app/models/user_profile.rb` — onboarding-only blank-gender check. Leave line 26’s `allow_nil: true`.
- `app/controllers/onboarding/steps_controller.rb` — `valid?(:onboarding)` in `handle_step_0`.
- `app/views/onboarding/_step_0.html.erb` — “(required)” on the label, `required` on the radios.
- `app/views/pages/privacy.html.erb` — line 74 only, so the policy no longer calls gender optional.
- `spec/models/user_profile_spec.rb` — context examples.
- `spec/requests/onboarding/steps_spec.rb` — replace the “advances with no profile payload” expectation.
- `features/step_definitions/onboarding_steps.rb` — “I continue through step 0” must select a gender before Continue.
- `features/onboarding/onboarding.feature` — one scenario that Continue with no selection stays on the step.

Do not change:

- `app/services/shopping/gap_analyzer.rb`
- `app/services/planner/recommendation_engine.rb`
- `app/services/avatars/prompt_builder.rb`
- `app/views/profiles/_personal.html.erb`
- `app/controllers/profiles_controller.rb`
- `UserProfile::GENDERS` and the onboarding labels Women’s / Men’s / Non-binary

## Tests

Model (`spec/models/user_profile_spec.rb`):

- A profile with `gender: nil` is `valid?` and is not `valid?(:onboarding)`. `errors[:gender]` is `Choose Women's, Men's, or Non-binary`.
- The same check passes for `female`, `male`, and `other`.
- `build(:user_profile)` / `create_profile!` with no gender still succeeds. That is the signup path.

Request (`spec/requests/onboarding/steps_spec.rb`), signed in as `:new_user`:

- Rewrite lines 21–27. `PATCH` with `height_cm` and no `user_profile` stays on step 0 (`:ok`), body includes `Choose Women's, Men's, or Non-binary` and `(required)`, `onboarding_step` stays 0, `profile.gender` stays nil, and no body measurement is written.
- `PATCH` with `user_profile: { birthday: "1990-01-15" }` and no gender does the same (the live form posts birthday and omits the radio). Birthday is not a substitute for the choice.
- `PATCH` with `gender: "female"` and measurements still redirects and saves height, as in the example at lines 10–18. Add the same advance for `male` and `other`.
- The invalid-birthday example (lines 29–35) already sends `gender: "female"` and should keep re-rendering `Use YYYY-MM-DD format` without advancing.

Cucumber:

- `When("I continue through step 0")` selects Women’s (`input[value='female']`) and then clicks Continue, so the later-step scenarios still leave step 0.
- Add a scenario next to “Invalid birthday blocks Continue”, not tagged `@javascript` (rack_test does not enforce HTML `required`). Sign up, click Continue with nothing selected, expect `Choose Women's, Men's, or Non-binary` and `Tell us about you`. Do not expect `Your style`.

## Risks

- `save!` does not run `on: :onboarding`. The controller has to call `valid?(:onboarding)` itself. Leaving `profile.valid?` in place means Continue still advances.
- Dropping `allow_nil`, or requiring gender on every save, breaks `User#ensure_profile!` and blocks Profile saves for anyone who already passed step 0 with a nil gender.
- HTML `required` is skipped by request specs and by Cucumber without `@javascript`. A `@javascript` scenario that only clicks Continue will stop on the browser tooltip and will not show the server sentence. Keep the new scenario off `@javascript`.
- Accounts that already continued past step 0 with a nil gender stay nil. This change does not send them back through onboarding, and shop and the planner keep the nil path for them.
- A posted `gender=""` fails inclusion and the new check, so both messages can show. The radios do not send that value.
- Non-binary (`other`) is a valid answer and still returns nil from `mapped_gender`, so shop does not narrow to men or women. That is current behavior for an explicit Non-binary choice, not the blank-answer bug.

## Out of scope

- Renaming Women’s / Men’s / Non-binary versus Female / Male / Other (issue #134). Onboarding labels stay. Profile → Personal still prints `g.humanize` (`app/views/profiles/_personal.html.erb` lines 16–22), which is Female, Male, and Other. Stored values stay `female`, `male`, and `other`.
- Changing `Shopping::GapAnalyzer#mapped_gender` for `other` or for a legacy nil, and changing the recommendation or avatar nil branches.
- Backfilling existing profiles, or forcing people who already finished step 0 to answer again.
- Requiring gender on the Profile personal form, or on `UserProfile` outside the `:onboarding` context.
- Making birthday or measurements required.
