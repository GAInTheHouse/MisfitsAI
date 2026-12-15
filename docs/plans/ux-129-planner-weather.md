# UX-129: Show planner weather, and stop serving raw JSON at `/weather`

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/129

## Problem

Week Plan, Outfits, and Today's outfits never show a temperature or conditions. The same account's `GET /weather` returns a live forecast (`temp_f` 60, `condition` "Rain", `location` "New York", `date` "2026-12-15"), and the generated week still dresses Tuesday date night and the other days in a striped tee and pink shorts. Opening `/weather` in the browser is a JSON document (Chrome's JSON viewer: black page, one line, Pretty-print) with no app navigation.

Expected: the week the outfits are for shows that forecast on the plan and on each outfit. A rainy or cool day that still gets shorts says so next to the recommendation. `/weather` is a normal page in the app layout, and JSON remains available for an explicit JSON request.

## Root cause

Weather is computed and then dropped on the floor. Nothing in `app/views` reads a forecast. Shorts survive because the picker never looks at bottoms or at `condition`, and 60°F misses the only temperature gate.

1. **Week Plan loads one forecast and never renders it.** `WeekPlansController#load_week_plan` sets `@forecast` from `Planner::Weather.forecast_for` (`app/controllers/week_plans_controller.rb`, `load_week_plan` / `default_weather_location`). `@forecast` is referenced nowhere else. `app/views/week_plans/show.html.erb`, `_week_plan.html.erb`, and `_day_row.html.erb` render the day name, date, calendar summary, and event-type pills only.

2. **Outfit pages never load weather.** `OutfitsController#index` and `#show` (`app/controllers/outfits_controller.rb`) and `TodayOutfitsController#show` (`app/controllers/today_outfits_controller.rb`) assign the week plan and recommendations only. `app/views/outfits/index.html.erb`, `app/views/outfits/_day_card.html.erb`, `app/views/outfits/show.html.erb`, `app/views/today_outfits/show.html.erb`, and `app/views/today_outfits/_segment.html.erb` show the date, event, garments, and explanation. No temperature or condition.

3. **The forecast used at generation is not stored.** `Planner::WeekPlanner.generate!` builds a per-date hash and passes it to `RecommendationEngine` (`app/services/planner/week_planner.rb`, the `forecasts =` block inside `generate!`), then `outfit_recommendations.create!` writes garments and event fields only. `outfit_recommendations` has no weather columns (`db/schema.rb`, `create_table "outfit_recommendations"`). A later page load cannot replay the conditions the engine saw unless it fetches again.

4. **`/weather` is a navigable URL that always renders JSON.** `config/routes.rb` maps `get "weather"` to `weather#show`. `WeatherController#show` (`app/controllers/weather_controller.rb`) calls `render json:` and has no `respond_to` and no `app/views/weather/` template. `ApplicationController#current_nav` treats `/weather` as the outfits section (`app/controllers/application_controller.rb`), so the path was wired like a page. The action requires a signed-in user. No view or JS calls `/weather` (only `spec/requests/weather_spec.rb`). A browser navigation therefore shows the raw payload with no layout and no link back. `spec/requests/weather_spec.rb` locks in that JSON body.

5. **Shorts on rain at 60°F are what the picker is written to do.** `Planner::RecommendationEngine#call` (`app/services/planner/recommendation_engine.rb`) uses the forecast only after the top and bottom are chosen:

   - `temp > 80` clears outerwear.
   - `temp < 60` adds the first outerwear piece when none was picked.
   - `condition` is never read. `Rain` changes nothing.
   - `60` fails `temp < 60`, so the cold branch does not run.
   - Bottoms come from `pick` over `BOTTOM_SUBCATEGORIES`, which includes `shorts`. No weather filter, and `date_night` does not exclude shorts.
   - `pick_outerwear` returns nil unless the event is `work_meeting` or `casual` (`OUTERWEAR_EVENTS`). Tuesday date night gets no coat from that method either.

   The engine spec only covers outerwear at 40°F and 85°F (`spec/services/planner/recommendation_engine_spec.rb`). It does not cover rain, 60°F, or shorts.

6. **The explanation sentence cannot carry the weather.** `Planner::Prompts.explanation_prompt` and `facts` (`app/services/planner/prompts.rb`) include the day, event, and garment facts. The system prompt asks for one sentence about the occasion. `ExplainOutfitJob#template_explanation` (`app/jobs/planner/explain_outfit_job.rb`) is a generic wardrobe sentence. The card can show an explanation and still say nothing about rain.

7. **`date` is stamped onto current conditions.** `Planner::Weather#fetch_forecast` (`app/services/planner/weather.rb`) calls OpenWeatherMap `GET /data/2.5/weather` (current conditions) and never sends `@date`. The hash echoes the requested date. `WeekPlanner` therefore applies one current snapshot to every day of the week. The JSON date `2026-12-15` is that stamp, not a daily forecast lookup. `WeekPlansController#default_weather_location` and `WeatherController#default_location` duplicate `Planner::Weather.location_for` and skip its `Etc/` guard.

## Proposed change

Display the forecast the app already returns. Explain shorts when that forecast is rainy or cool. Serve HTML at `/weather` for a normal browser request. Leave the outfit picker rules alone: the issue asks for the conditions on screen and a note next to shorts, and the picker is why the shorts are there.

1. **One current-conditions read, shared by the planner pages.** Add something like `Planner::Weather.current_for(user)` that calls `forecast_for(location: location_for(user))`. Use it from `WeekPlansController#load_week_plan` (replace the private location copy), `OutfitsController#index` and `#show`, and `TodayOutfitsController#show`. Pass the hash into the outfit partials as a local (`forecast:`).

2. **Render it on the plan and on each outfit.** A partial such as `app/views/shared/_forecast.html.erb` prints location, condition, and temperature (`New York · Rain · 60°F`). Mount it under the Week Plan intro (`app/views/week_plans/show.html.erb`), on the Outfits page (`app/views/outfits/index.html.erb` and `_day_card.html.erb`), on Today's outfits (`app/views/today_outfits/show.html.erb` and `_segment.html.erb`), and on the outfit show page (`app/views/outfits/show.html.erb`). Label the line as current conditions in that city. `fetch_forecast` ignores `date`, so this line is today's reading applied to the week, which is the same snapshot generation used. Do not label Saturday with that reading as "Saturday's forecast."

3. **Shorts note, deterministic, next to the recommendation.** A helper (for example `WeatherHelper#shorts_weather_note(bottom:, forecast:)`) returns nil or one sentence. Show it on the day card, the today segment, and the outfit show page, beside the items. Week Plan does not list garments, so the note lives on the outfit surfaces; the plan page still shows the forecast strip.

   Trigger when `forecast` is present, the bottom is shorts, and the day is rainy or cool:

   - Shorts: `category == "bottom"` and (`sub_category` normalizes to `shorts`, or `name` matches `/\bshorts\b/i`).
   - Rainy: `condition` matches `/\A(rain|drizzle|thunderstorm)\z/i` (OpenWeather `weather.main` groups; the reported value is `Rain`).
   - Cool: `temp_f <= 60`, so the reported 60°F day is included. The engine's outerwear gate is a strict `< 60` and does not apply here.

   Copy: `"#{condition}, #{temp_f}°F — shorts are a light pick for this weather."` For the reported case: "Rain, 60°F — shorts are a light pick for this weather."

4. **HTML at `/weather`, JSON when asked.** In `WeatherController#show`, load `@forecast` with `Planner::Weather.location_for(current_user)` (drop the private copy) and:

   ```ruby
   respond_to do |format|
     format.html
     format.json { render json: @forecast }
   end
   ```

   Add `app/views/weather/show.html.erb` inside the application layout: the same forecast line, the date, and links to `week_plan_path` and `outfits_path`. A browser `Accept: text/html` request then has nav and a way back. `GET /weather` with `Accept: application/json` keeps today's payload (`temp_f`, `condition`, `location`, `date`).

5. **Hide the sunny fallback.** `default_forecast` (`app/services/planner/weather.rb`) returns 72°F and `Sunny` when the key is missing, the HTTP call fails, or the body does not parse, and that hash looks like a real forecast. Add `fallback: true` on that hash and `fallback: false` on a parsed response. The partial renders the strip and the shorts note only when `fallback` is false. An extra key stays compatible with `spec/requests/weather_spec.rb`, which uses `include`.

Out of scope for this change: teaching `RecommendationEngine` to drop shorts, lowering the `< 60` outerwear gate, or calling OpenWeather's 5-day `/data/2.5/forecast` so each date is real. Those would change what gets worn, not just what is on screen. The date stamp in root cause 7 is why the UI copy must say "current conditions."

## Files to touch

- `app/services/planner/weather.rb` — `current_for`, `fallback` flag on both hashes.
- `app/controllers/week_plans_controller.rb` — load the forecast through `location_for`.
- `app/controllers/outfits_controller.rb` — `@forecast` on index and show.
- `app/controllers/today_outfits_controller.rb` — `@forecast` on show.
- `app/controllers/weather_controller.rb` — `respond_to` HTML and JSON; use `location_for`.
- `app/helpers/weather_helper.rb` (new) — `shorts_weather_note`.
- `app/views/shared/_forecast.html.erb` (new).
- `app/views/weather/show.html.erb` (new).
- `app/views/week_plans/show.html.erb`
- `app/views/outfits/index.html.erb`
- `app/views/outfits/_day_card.html.erb`
- `app/views/outfits/show.html.erb`
- `app/views/today_outfits/show.html.erb`
- `app/views/today_outfits/_segment.html.erb`
- `spec/services/planner/weather_spec.rb` — fallback flag.
- `spec/requests/weather_spec.rb` — JSON accept header; HTML example.
- `spec/requests/planner/outfits_tabs_spec.rb` and `spec/requests/planner/today_outfits_spec.rb` — forecast line and shorts note.
- New request example for `GET /week_plan` (no week-plan request spec exists today).
- Helper spec for the shorts note thresholds.

Do not change `app/services/planner/recommendation_engine.rb` in this fix.

## Risks

- **The line is current conditions, repeated across the week.** Generation already does that, because `fetch_forecast` ignores `date`. Copy that says "Saturday · Rain" would be wrong. A later 5-day forecast change has to update `spec/support/webmock.rb` and `features/support/stubs/weather.rb`, which only stub `/data/2.5/weather`. `WeekPlanner.generate!` rescues forecast errors to `nil`; a new unstubbed URL would drop weather inside tests and change outerwear.
- **`fallback: true` changes a hash the engine already receives.** The engine only reads `temp_f` / `temp`, so the extra key is safe. Callers that compare the hash with `eq` (the Faraday example in `spec/services/planner/weather_spec.rb`) need the new key.
- **Request-spec format negotiation.** `get "/weather"` today hits `render json:` regardless of Accept. After `respond_to`, a spec that does not ask for JSON can land on HTML. Existing examples should pass `as: :json` (or `Accept: application/json`).
- **Shorts detection.** A bottom whose name is "shorts" but whose `sub_category` is `chinos` should still match the name rule. A garment named "short sleeve" should not; use a word boundary.
- **60°F boundary.** `<= 60` is for the note only. Leaving the engine at `temp < 60` means a 60°F day still gets no weather-driven coat. That matches this issue's suggested fix. Changing the gate would be a different change and still would not remove shorts.
- **Live fetch on every planner page.** `forecast_for` has a 5s timeout and already runs on Week Plan. Outfits and Today's outfits would add the same call. A slow OpenWeather response delays those pages the way it already can delay Week Plan. The fallback flag keeps a failure from rendering "Sunny, 72°F".
- **Turbo replacements.** `ExplainOutfitJob#broadcast_card` re-renders `outfits/day_card` and `today_outfits/segment` without a `forecast` local. The partials should tolerate a missing local and skip the strip, or the job should pass the current forecast. A missing local must not raise when the explanation arrives.
- **Auth.** `/weather` stays behind `authenticate_user!`. The HTML page is for a signed-in user who opens the URL, which is the case in the issue.

## Test plan

- `spec/services/planner/weather_spec.rb`: missing API key includes `fallback: true` and still includes `temp_f: 72`, `condition: "Sunny"`. A parsed OpenWeather body includes `fallback: false`.
- Helper spec: Rain at 60°F plus a bottom named "Pink Shorts" (or `sub_category: "shorts"`) returns the note. Rain at 70°F with shorts returns the note (rain alone). Clear at 61°F with shorts returns nil. Clear at 60°F with shorts returns the note. Rain at 60°F with chinos returns nil. `fallback: true` returns nil. Name "short sleeve tee" as a top returns nil.
- `GET /week_plan` as a signed-in user, with `Planner::Weather.forecast_for` stubbed to the issue payload: response body includes `Rain` and `60`. With `fallback: true`, the body does not include a fabricated `Sunny` strip.
- `GET /outfits` and `GET /outfits/today` with that stub and a recommendation whose bottom is shorts: body includes the forecast line and "shorts are a light pick for this weather." A chinos recommendation includes the forecast line and omits the note.
- `GET /outfits/:id` for that shorts recommendation includes the note.
- `GET /weather` with default Accept: HTML, layout nav present, body includes `Rain`, `60`, and links to the week plan and outfits, and the body is not a single JSON object. `GET /weather`, `as: :json`: `200`, parsed body includes `temp_f`, `condition`, `location`, `date`. Existing location and invalid-date examples keep passing under `as: :json`.
- `bundle exec rspec spec/requests/weather_spec.rb spec/services/planner/weather_spec.rb spec/requests/planner/outfits_tabs_spec.rb spec/requests/planner/today_outfits_spec.rb` plus the new week-plan and helper examples.
- Cucumber `features/planner/weather_outfits.feature` stays as-is (it covers outerwear at 48°F and 88°F, not this UI).
- Manual: on the demo account, Week Plan, Outfits, and Today's outfits show "New York · Rain · 60°F" (or whatever `/weather` returns that day). The pink-shorts outfits show the note. `/weather` renders inside the app with links back. `/weather` as JSON still returns the four fields.
