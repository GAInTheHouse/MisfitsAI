# UX-117: First-week outfits are in the past and argue with themselves

GitHub: [GAInTheHouse/MisfitsAI#117](https://github.com/GAInTheHouse/MisfitsAI/issues/117)

Onboarding step 6 of 6 is `onboarding_step` 5, rendered by `app/views/onboarding/_step_5.html.erb` (`app/views/onboarding/show.html.erb` prints "Step <%= @step + 1 %> of 6"). Captured on the demo at 1280px on December 14, 2026.

## Problem

The first-week screen does four things that contradict each other:

1. It presents November 30–December 6 as "your first week" on December 14. Cards use `strftime("%B %-d")`, so the year is omitted. Those dates match `Planner::WeekPlanner::DEMO_WEEK`: offset 0 is a work meeting (November 30) and offset 2 is gym (December 2).
2. The intro stays on "We're putting together 7 looks for you. Explanations stream in as they're ready." after the cards and their explanations are already on screen.
3. Copy fights the outfit. The gym card shows a Nehru jacket, striped tee, and pink shorts and then says that combination is mismatched and uncomfortable. Work-meeting cards show "Missing top and bottom — add to wardrobe" and then praise the jacket-only outfit.
4. Generate look succeeds and draws black shoes that are not in the wardrobe.

## Root cause

### Past week

Nothing hardcodes November 30. The week is frozen when the user leaves wardrobe review, then step 6 redisplays that row forever.

- `Onboarding::StepsController#handle_step_3` (`app/controllers/onboarding/steps_controller.rb`) calls `Planner::WeekPlanner.ensure_week!`, `apply_demo_week!`, and `generate!`.
- `Planner::Week.current_start` (`app/services/planner/week.rb`) is the Monday of "today" in the user's time zone (default `America/New_York`). December 14, 2026 is a Monday, so a plan created that day starts December 14. November 30, 2026 is the Monday two weeks earlier. A plan created any day in November 30–December 6 keeps `week_start` of November 30.
- `render_step` loads `current_user.week_plans.order(created_at: :desc).first`. `show` does not call `ensure_week!`. Returning to step 6 in a later week still renders the old plan.
- `apply_demo_week!` (`app/services/planner/week_planner.rb`) writes `DEMO_WEEK` onto `week_start + offset`. Card dates are `rec.date` in `app/views/outfits/_day_card.html.erb`.

### Intro never finishes

The streaming sentence in `_step_5.html.erb` is static HTML. It does not look at `explanation` or `explanation_status`. `Planner::ExplainOutfitJob#broadcast_card` replaces the day card (`outfits/day_card`) and the today timeline segment. It does not replace the intro, so the line cannot update when the last explanation lands.

### Explanations contradict the clothes

Two independent writers share one card.

- `app/views/outfits/_day_card.html.erb` sets `missing_top` / `missing_bottom` when there is no dress and that slot is nil, then always prints `rec.explanation` underneath `outfits/_missing_banner.html.erb`.
- `Planner::Prompts.facts` records "Top: no suitable item found" and "Bottom: no suitable item found", but `EXPLANATION_SYSTEM` still asks for one sentence on why the outfit suits and says "describe what works." `ExplainOutfitJob` stores the model's first sentence whenever generation succeeds. The neutral template ("best available pieces") runs only after `Ai::QuotaExceededError`, `Ai::DisabledError`, or a second `Ai::Error`. There is no check for "mismatched," "uncomfortable," or other criticism.
- Work days miss top and bottom on purpose when the wardrobe has no formal, business, or smart-casual separates. `FORMALITY_CHAINS["work_meeting"]` in `app/services/planner/recommendation_engine.rb` has no casual tier. `pick_outerwear` still runs for `work_meeting` (`OUTERWEAR_EVENTS`) and does not require a top or bottom. The banner is right; the praise is the bug.
- The gym jacket is the cold-weather override, not `pick_outerwear`. That method returns nil unless the event is `work_meeting` or `casual`. `RecommendationEngine#call` then does `outerwear ||= pool.select { |g| g.category == "outerwear" }.first if temp < 60`, for every event, with no `gym_allowed?` filter. `Planner::Weather#fetch_forecast` calls OpenWeatherMap `/data/2.5/weather` (current conditions) and never sends `@date`, so a cold day in the user's city attaches the first outerwear row to the gym outfit. A Nehru jacket plus a striped tee is what the explainer then calls mismatched, and the card still recommends it.

### Invented shoes

`OutfitRecommendation#garments_in_display_order` is only the assigned slots. `Avatars::OutfitPreviewJob#build_outfit_desc` lists those names, or the phrase "a complete outfit" when the list is empty. `Avatars::Prompts.outfit_subject` asks for a complete head-to-toe outfit. `outfit_gemini` asks for a full-body figure "wearing ALL of the clothing items shown." Neither prompt says to omit footwear when `shoes` is nil, or to avoid garments that are not in the list. Imagen subject mode gets the avatar plus that text, so it has no garment pixels to stay inside. The collage fallback only pastes owned images; the invented sneakers come from the image models. `pick_shoes` returns nil when the wardrobe has no shoes, which is the usual onboarding case for a photo wardrobe of jacket, tee, and shorts.

## Proposed change

Do this in the existing onboarding and planner paths. Do not add a second week generator.

1. **Show the current week when step 6 renders.** In `render_step`, when `@step == 5`, if there is no plan or `week_plan.week_start` is before `Planner::Week.current_start(user)`, run the same `ensure_week!` / `apply_demo_week!` / `generate!` sequence `handle_step_3` already uses, then render that plan. On December 14 that week is December 14–20, which is the upcoming week. Put the range on the intro ("December 14–20") so the first card can be checked against it. Keep Monday-start weeks; do not switch the planner to a rolling seven days. Rebuilding only when the stored week is already over avoids wiping a plan the user generated earlier today.
2. **Retire the streaming line once explanations exist.** If any recommendation is still `explanation_status == "pending"` and `explanation` is blank, keep the current sentence. Otherwise say the week is ready. Give the paragraph a stable id and replace it from `ExplainOutfitJob` when the last explanation is saved, the same way the job already replaces the day card. A failed explanation (`explanation_status == "failed"`) counts as finished so the intro cannot stick.
3. **Make the sentence match the slots.** If top and bottom are missing and there is no dress, do not call the stylist prompt. Leave `explanation` blank, or store one gap sentence that names the missing slots, and do not render a second paragraph under the banner. The banner already says what to add. Extend `EXPLANATION_SYSTEM` so a complete outfit is not described as mismatched, uncomfortable, wrong, or incomplete. If the model returns that kind of sentence, store the existing template sentence instead of the critique. In `RecommendationEngine#call`, do not let the `temp < 60` branch attach outerwear the event would not otherwise wear. Gym should stay jacket-free unless a later, explicit gym outerwear rule exists. Do not satisfy "missing top and bottom" by dropping casual tees into work meetings; the formality chain is doing the right thing.
4. **Keep generated figures to owned garments.** In `outfit_subject` and `outfit_gemini`, say the figure wears only the listed items and must not add shoes, bags, layers, or other clothing. When `rec.shoes` is nil, say that no shoes are in the outfit and not to draw footwear. Stop using "a complete outfit" for an empty description. The collage path can stay as the no-model fallback.

## Files to touch

- `app/controllers/onboarding/steps_controller.rb` — refresh a stale week inside `render_step` for step 5.
- `app/views/onboarding/_step_5.html.erb` — week range, intro that depends on explanation status, turbo target for that intro.
- `app/jobs/planner/explain_outfit_job.rb` — gap copy when slots are missing; reject a negative sentence; broadcast the intro when nothing is still pending.
- `app/services/planner/prompts.rb` — system prompt constraint; facts or a helper the job can use to detect a missing top and bottom.
- `app/views/outfits/_day_card.html.erb` — do not print `rec.explanation` under the missing-slot banner. Shared with the planner and today view; that is intended.
- `app/services/planner/recommendation_engine.rb` — cold-weather outerwear must not bypass `pick_outerwear` / `gym_allowed?`.
- `app/services/avatars/prompts.rb` and `app/jobs/avatars/outfit_preview_job.rb` — listed garments only; explicit "no shoes" when the shoes slot is empty.
- Specs next to those files: `spec/requests/onboarding/steps_spec.rb`, `spec/jobs/planner/explain_outfit_job_spec.rb`, `spec/services/planner/recommendation_engine_spec.rb` (and the edge-case spec if gym outerwear is covered there), `spec/services/avatars/prompts_spec.rb`, `spec/jobs/avatars/outfit_preview_job_spec.rb`. The preview spec currently expects the prompt to include "a complete outfit" for an empty recommendation; that expectation changes with the prompt.

Leave `app/services/planner/weather.rb` alone in this change. It is why every day of the week shares today's temperature, but the outfit bug is the unfiltered outerwear fallback. A dated forecast is a separate fix.

## Risks

- Regenerating on view enqueues seven `ExplainOutfitJob`s and replaces recommendations. Gate it on `week_start < current Monday` so a refresh during the same week does not double-charge or wipe worn outfits. `generate!` already keeps dates with `worn_at` set; a brand-new current week has none.
- `apply_demo_week!` on the new week marks the plan `source: "demo"` and clears calendar events for those dates. That matches what step 3 already does. Do not run it for a user who already connected a calendar on this week; step 6 is still pre-completion onboarding, so that case should not exist, but the guard is cheap.
- The day card is shared. Hiding the praise paragraph when a slot is missing also changes `/outfits` and the week plan. That is the same bug, but it is a visible planner change.
- A stricter image prompt can produce bare feet, cropped ankles, or more failed generations. The collage fallback still has to run when both image calls fail.
- Blocking the cold-weather `.first` outerwear pick changes gym days in production for every cold forecast, not only onboarding. Work and casual days should keep `pick_outerwear`. The existing cold-weather spec stubs `pick_outerwear` and uses a casual event; add a gym example so the fallback cannot regress.
- Do not loosen `FORMALITY_CHAINS` to fill work days with casual pieces. That would remove the missing-slot banner by recommending the wrong clothes.

## Test plan

- Travel to December 14, 2026 with a user on step 5 whose only week plan starts November 30. `GET /onboarding` shows December 14–20, the demo event sequence, and an intro that names that range. A second request in the same week does not enqueue another seven explanation jobs.
- A user who finishes step 3 on December 14 and opens step 6 the same day sees December 14–20 without a second generate.
- With all seven explanations present, the intro is not the streaming sentence. With one `explanation_status: "pending"` and a blank explanation, the streaming sentence remains, and the job's broadcast removes it after that row is saved.
- A work-meeting recommendation with outerwear only, no top, bottom, or dress, renders the missing-slot banner and no sentence that praises the jacket. The explanation job does not call `grounded_text` for that row.
- A complete outfit whose model text contains "mismatched" or "uncomfortable" is stored as the template sentence, not the critique.
- A gym day with a forecast under 60°F and a Nehru-style outerwear garment does not assign that garment. A work-meeting day in the same forecast still may.
- The Imagen and Gemini prompts for an outfit with no shoes include the garment names, say not to add footwear, and do not say "a complete outfit." A collage preview still attaches when image generation is disabled.
- Existing onboarding step transitions, week generation counts, and the "best available pieces" fallback when the text client raises still pass.
