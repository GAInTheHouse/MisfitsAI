# 171 — Onboarding measurements are centimetres only

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/171

## Problem

The first onboarding screen, “Tell us about you”, asks for height, weight, chest, waist, hips, and inseam in centimetres and kilograms only. Profile → Body measurements, which the same person can open next, already offers “Metric (cm, kg)” and “US / Imperial (ft, in, lb)”.

The issue calls this “Onboarding step 1”. The progress label is 1-based: `app/views/onboarding/show.html.erb:12` prints `Step <%= @step + 1 %> of 6`. Stored `onboarding_step == 0` renders `app/views/onboarding/_step_0.html.erb`. Stored step 1 is “Your style” (`handle_step_1`, `app/controllers/onboarding/steps_controller.rb:53-58`) and does not collect measurements.

Account data in the issue (180 cm, 75 kg) already round-trips into Profile because both screens store `body_measurements` in cm/kg. What is missing on first entry is the unit choice, and saving that choice on the row so Profile opens in the same system.

## Root cause

Onboarding step 0 renders six metric inputs and writes those columns directly. It never permits a unit, never permits feet/inches/pounds, and never calls the converter Profile already uses.

- `app/views/onboarding/_step_0.html.erb:39-45` — the only labels are “Height (cm)”, “Weight (kg)”, “Chest / Bust (cm)”, “Waist (cm)”, “Hips (cm)”, and “Inseam (cm)”.
- `app/views/onboarding/_step_0.html.erb:49-51` — each input posts a top-level metric name (`name="height_cm"`, and the same for the other five) and fills it from `measurement.public_send(field)`, which is the stored cm/kg value.
- `app/controllers/onboarding/steps_controller.rb:167-169` — `measurement_params` permits only `:height_cm, :weight_kg, :chest_cm, :waist_cm, :hips_cm, :inseam_cm`.
- `app/controllers/onboarding/steps_controller.rb:42-45` — when any of those values is present, `handle_step_0` does `m.update(m_params)` on `BodyMeasurement`. That skips `Profiles::MeasurementForm`, so nothing converts imperial input and `measurement_system` stays the column default `"metric"` (`db/schema.rb:76`).
- `app/controllers/onboarding/steps_controller.rb:148` — a re-render builds `@measurement` from the saved row (or a new `BodyMeasurement`), not from a form that can show feet and pounds. `app/views/onboarding/show.html.erb:14-16` passes that model into every step partial.

Profile already has the switch and the conversion. Storage stays cm/kg (`app/services/profiles/measurement_form.rb:4-9`).

- `app/views/profiles/_measurements.html.erb:15-27` — radios `body_measurement[measurement_system]` for `metric` and `imperial`, labeled “Metric (cm, kg)” and “US / Imperial (ft, in, lb)”.
- `app/views/profiles/_measurements.html.erb:29-50` — two groups, `data-system="metric"` and `data-system="imperial"`. Imperial height is feet plus inches (`height_ft`, `height_in`); weight is `weight_lb`; chest, waist, hips, and inseam are inches.
- `app/views/profiles/_measurement_field.html.erb:1` — strict locals `(name:, label:, value:, active:, step: 0.1)`.
- `app/views/profiles/_measurement_field.html.erb:5-7` — `name="body_measurement[...]"`, `data-unit-field`, and `disabled` unless that group is active. Disabled inputs are not submitted.
- `app/javascript/controllers/profile/measurement_units_controller.js:17-20` and `:29-51` — `profile--measurement-units` converts the typed values when the radio changes (`CM_PER_INCH = 2.54`, `KG_PER_POUND = 0.45359237`).
- `app/javascript/controllers/profile/measurement_units_controller.js:53-58` — the hidden group is disabled so only the chosen system is posted.
- `app/javascript/controllers/profile/measurement_units_controller.js:62` — the checked system is `input[name='body_measurement[measurement_system]']`. A different radio name leaves the browser switch on metric.
- `app/javascript/controllers/profile/measurement_units_controller.js:81-83` — fields are found with `[data-unit-field]`, not by input name.
- `app/controllers/measurements_controller.rb:7-9` and `:39-41` — `MeasurementsController#update` permits `:measurement_system` plus `Profiles::MeasurementForm::INPUT_FIELDS` and saves through `Profiles::MeasurementForm`.
- `app/services/profiles/measurement_form.rb:13-14` — `CM_PER_INCH = BigDecimal("2.54")`, `KG_PER_POUND = BigDecimal("0.45359237")`.
- `app/services/profiles/measurement_form.rb:27-30` — metric keys are the six cm/kg fields; imperial keys are `height_ft`, `height_in`, `weight_lb`, `chest_in`, `waist_in`, `hips_in`, `inseam_in`.
- `app/services/profiles/measurement_form.rb:50-58` — `save` converts the active system to cm/kg, checks `RANGES` (`:18-19`), and writes `measurement_system`.
- `app/services/profiles/measurement_form.rb:75-115` — display and parse for feet/inches and pounds. `from_imperial` rounds metric values to two decimals, which is why 165 lb is stored as 74.84 kg.
- `app/controllers/profiles_controller.rb:10` — Profile show builds `Profiles::MeasurementForm` with no params, so the saved system decides which group is visible.

`app/javascript/controllers/index.js:4` eager-loads every Stimulus controller, so `profile--measurement-units` is already on the onboarding page. No new controller file.

## Proposed fix

Reuse `Profiles::MeasurementForm` and the Profile unit markup. Do not add a second converter, and do not post the onboarding step to `measurements_path`. Gender and birthday still submit with the measurements to `onboarding_path`.

1. Extract the unit fieldset and both groups from `app/views/profiles/_measurements.html.erb:15-50` into `app/views/profiles/_measurement_inputs.html.erb`. Locals: `form` (`Profiles::MeasurementForm`) and `track_dirty: true`. The partial renders the same radios, the same `data-profile--measurement-units-target="group"` wrappers, the same `data-system` values, and the same `profiles/measurement_field` calls, including the feet/inches pair and `step: 1` on height feet. `_measurements.html.erb` keeps the card, the `form_with` to `measurements_path`, the turbo frame, `data-controller="shared--dirty-form profile--measurement-units"`, the error sentence, and the Save / Discard bar, and renders this partial inside the form. Profile’s data attributes stay as they are so the existing unit-switch and Discard behavior still work.

2. Extend the strict locals on `app/views/profiles/_measurement_field.html.erb:1` with `track_dirty: true`. Emit `data-action="input->shared--dirty-form#changed"` only when `track_dirty` is true. Profile does not pass the local, so it stays unchanged. Onboarding passes false. The onboarding form has no discard bar; attaching `shared--dirty-form` there would look for a missing `bar` target.

3. Replace the six inputs in `app/views/onboarding/_step_0.html.erb:38-55` with that partial. Put `data-controller="profile--measurement-units"` on the `<details>` element (or another wrapper that contains the partial). Do not put that controller on the outer onboarding form, and do not put a second copy on the partial, or Profile would nest two controllers and convert twice. Leave the “+ Add measurements (optional)” summary. Add `open` on `<details>` when `form.errors.any?` so a range error is visible. Render `form.errors.full_messages.to_sentence` inside the panel.

4. In `Onboarding::StepsController#render_step`, build `@measurement_form ||= Profiles::MeasurementForm.new(measurement: current_user.body_measurement || BodyMeasurement.new)` and pass `measurement_form:` from `app/views/onboarding/show.html.erb:14-19`. Step 0 is the only partial that reads it. Other steps ignore the extra local. A failed save must assign `@measurement_form` before `render_step` so `||=` does not replace the submitted form. `MeasurementForm#values` (`measurement_form.rb:44-45`) redisplays what was typed after a failed save.

5. Change `measurement_params` so it matches `MeasurementsController`: return `{}` when `params[:body_measurement]` is absent; otherwise `permit(:measurement_system, *Profiles::MeasurementForm::INPUT_FIELDS.values.flatten)`. Keep posting under `body_measurement[...]` because the Stimulus controller’s radio selector is that name.

6. In `handle_step_0`, keep validating and saving the profile first. Then, only if any `INPUT_FIELDS` value is `present?`, call `Profiles::MeasurementForm.new(measurement:, params: measurement_params).save` on `current_user.body_measurement || current_user.build_body_measurement`. The unit radio does not count as a value: choosing imperial and leaving every field blank must not insert a row. On `save` returning false, do not call `advance_to(1)`; re-render step 0 with that form. On success, the form has stored cm/kg and `measurement_system`, and the step advances as it does today.

   When the profile itself is invalid, still build the form with the submitted params for display, and do not call `save`. That keeps typed feet and pounds on the birthday error re-render.

`save` writes `measurement_system`, so someone who enters 5 ft 10 in and 165 lb on this step later sees “US / Imperial” on Profile, with those imperial values, not the converted centimetres under the metric radio.

## Files

- `app/views/profiles/_measurement_inputs.html.erb` — new partial, the radios and both unit groups.
- `app/views/profiles/_measurements.html.erb` — render the partial; leave the form, errors, and save bar.
- `app/views/profiles/_measurement_field.html.erb` — optional `track_dirty` local, default true.
- `app/views/onboarding/_step_0.html.erb` — mount the partial and the existing Stimulus controller; show form errors.
- `app/views/onboarding/show.html.erb` — pass `measurement_form`.
- `app/controllers/onboarding/steps_controller.rb` — permit the Profile param list, save through `Profiles::MeasurementForm`, stay on step 0 when conversion or range checks fail.
- `spec/requests/onboarding/steps_spec.rb` — update the two step 0 measurement examples and add the cases under Tests.

No change to `Profiles::MeasurementForm`, `measurement_units_controller.js`, `MeasurementsController`, `BodyMeasurement`, or the schema. The constants and the permit list stay the single implementation.

## Tests

`spec/services/profiles/measurement_form_spec.rb` and `spec/requests/profile_measurements_spec.rb` already cover conversion, ranges, and the Profile round trip. Do not copy those examples. `features/profile/profile.feature` (“Save measurements in US/imperial units” and “Switching units converts what I typed”) must keep passing without edits; they lock the markup this plan moves.

`spec/requests/onboarding/steps_spec.rb` posts top-level `height_cm` / `weight_kg` (`:11-14` and `:22`). After the param move those keys are ignored. Nest them under `body_measurement` with `measurement_system: "metric"` and keep the current expectations (`height_cm` 170 / `weight_kg` 65, and `height_cm` 168).

Add request examples on step 0:

- `GET /onboarding` includes “Metric (cm, kg)”, “US / Imperial (ft, in, lb)”, “Height (cm)”, and “Height (ft)”.
- Imperial submit `height_ft: "5"`, `height_in: "10"`, `weight_lb: "165"` stores `measurement_system: "imperial"`, `height_cm: BigDecimal("177.8")`, `weight_kg: BigDecimal("74.84")`, advances to step 1, and `GET /profile` shows `#measurement_system_imperial` checked and `#height_ft` value `"5"`. `ProfilesController` skips `require_onboarding!` (`app/controllers/profiles_controller.rb:5`), so the profile page is reachable mid-onboarding. These are the same numbers Profile already asserts.
- `weight_lb: "900"` re-renders step 0 with status 200, includes “Weight must be between 44 and 661 lb”, leaves `onboarding_step` at 0, and does not create a `body_measurement`. Onboarding already uses 200 for the birthday error (`steps_spec.rb:29-34`); do not switch that to 422.
- `measurement_system: "imperial"` with blank value fields still advances and leaves `body_measurement` nil.
- A birthday of `"not-a-date"` plus `height_ft: "5"` re-renders step 0, does not save a measurement, and still includes the feet value in the body.

No new Cucumber scenario. The onboarding feature never fills this panel.

## Risks

The two existing step 0 request examples save nothing until their params move under `body_measurement`. That is the intended form contract. There is no public client of the old top-level keys.

`MeasurementForm` ranges (`50..250` cm for height, `20..300` kg for weight, and the circumference ranges at `measurement_form.rb:18-19`) are tighter than `BodyMeasurement`’s `greater_than: 0, less_than: 300` (`app/models/body_measurement.rb:12-14`). A value such as 40 cm that `update` would store today is rejected, and the step stays put. That matches Profile. 170 and 168, the values the current specs use, pass both checks.

`profile.save!` still runs before the measurement save (`steps_controller.rb:40-45`). A bad weight leaves gender and birthday saved and `onboarding_step` at 0. Reloading the step shows the saved profile and, because the form is kept, the weight the person typed.

The extracted partial has to keep Profile’s radio name, field ids, `data-unit-field`, `data-system`, group target, and dirty-form action. Dropping any of those breaks the Profile cucumber scenarios that switch units and discard.

The Stimulus controller only looks inside its own element for `body_measurement[measurement_system]`. The controller element has to wrap the shared partial. It must not also wrap a second copy of the same controller.

Inactive inputs stay disabled in the HTML (`_measurement_field.html.erb:6`) before Stimulus connects, so a no-JS submit still posts one system. `MeasurementForm` reads only the active system’s keys.

Choosing a unit and submitting blanks must not create a row. Gating on `INPUT_FIELDS` being present, not on `measurement_system`, is what keeps the panel optional.

## Out of scope

- Changing stored units. Planner, avatar prompts, and `Profiles::Context` keep reading cm/kg.
- Editing `Profiles::MeasurementForm`, the Stimulus conversion, or `MeasurementsController`. Onboarding calls them.
- Opening “Add measurements” on first paint when the row is empty. Open it only when the form has errors.
- Saving a unit preference when every measurement field is blank.
- Remembering imperial across a later Profile visit if this step never saved a row.
- Step 1 style copy, or any other onboarding step.
- Rewriting unit labels into locale files.
- Clearing previously saved measurements when the person reopens step 0 and submits blanks. Today `any? { |_, v| v.present? }` skips `update` in that case (`steps_controller.rb:42-45`). Keep that. Profile’s form does clear blanks; this step does not start doing so.
- New cucumber coverage for the panel.
