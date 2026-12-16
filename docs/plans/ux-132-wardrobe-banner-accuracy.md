# UX-132: Limited-wardrobe banner matches the outfits

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/132

This is not closed issue #61. #61 was a four-item closet (tee, PJ, jeans, bomber) where the bomber was included and the same combination repeated all week. Here the banner is new, the closet is one top, one bottom, and one outerwear piece, and the generated outfits leave the jacket off.

Do not change which garments `RecommendationEngine` selects. The note should match the outfits. If the jacket is left off on purpose, the note should say that.

## Problem

On `/outfits`, a wardrobe with one top, one bottom, and one outerwear piece (Nehru jacket) shows:

> Limited wardrobe — expect repeats.
> Only one top, bottom, and outerwear piece in your wardrobe — these slots will appear every day. Add more items to get variety.

Monday and Tuesday (Date night) then show only the striped tee and pink shorts. Tuesday's explanation still calls that pair a date-night look ("perfect for a casual and fun date night"). The unused jacket reads as a bug because the banner said it would appear every day.

The link breaks inside the phrase. The outfits column is `max-w-3xl`, so the wrap happens inside that column, not only on a phone. At 768px "Add" stays on the first line and "more items" starts the next. At 1280px "items" sits alone on the next line.

## Root cause

The banner is an inventory count. It never looks at the week's recommendations.

`OutfitsController#index` (`app/controllers/outfits_controller.rb`) sets:

```ruby
slot_counts = current_user.garments.visible.group(:category).count
@non_rotating_slots = %w[top bottom outerwear shoes].select { |cat| slot_counts.fetch(cat, 0) == 1 }
```

`app/views/outfits/index.html.erb` renders `app/views/outfits/_small_wardrobe_banner.html.erb` whenever that list is non-empty. The partial joins the slot nouns with `to_sentence` and always writes "will appear every day." "Only one" plus that list is also bad grammar ("Only one top, bottom, and outerwear piece"). The "Add more items" anchor is an inline link with no `whitespace-nowrap`, so the browser breaks it at the spaces.

The jacket is omitted by the planner, not by the banner's count.

`Planner::RecommendationEngine` (`app/services/planner/recommendation_engine.rb`):

- `OUTERWEAR_EVENTS` is only `work_meeting` and `casual`. `pick_outerwear` returns nil for `date_night`, `gym`, and `none`.
- Tops and bottoms rewrite `none` to `casual` (`type = displayed == "none" ? "casual" : displayed`). Outerwear uses the raw `displayed` event type, so a day with no major event is dressed as casual separates and still gets no jacket. The edge-case spec "treats a none event like casual" only asserts top and bottom.
- After that pick, a forecast overrides it. Hotter than 80°F clears outerwear on every event. Colder than 60°F forces the first outerwear piece, including onto date night. 60°F and 80°F do neither (`temp > 80`, `temp < 60`).
- `Planner::Weather::DEFAULT_TEMP_F` is 72, and `forecast_for` returns that default when the API key is missing or the call fails. `WeekPlanner.generate!` almost always passes a forecast. At 72°F only the event-type rule runs, so date night and no-event days leave the Nehru jacket off. A work or casual day at 72°F would include it. Both reported days omit it, which is what `none` (Monday's default from `WeekPlanner.ensure_week!`) plus `date_night` produce at a mild forecast. A forecast above 80°F would strip the jacket from work and casual days too.

Date night still uses the shorts because that is a legal fallback, and the copy asks the model to praise it.

- `FORMALITY_CHAINS["date_night"]` is smart-casual, then casual, then formal/business. With only a casual tee and casual shorts, `pick` takes the casual tier.
- The day card (`app/views/outfits/_day_card.html.erb`) labels the row with `Planner::Prompts.event_label`, which is "Date night" from `config/options.yml`. That label is the calendar event.
- `Planner::ExplainOutfitJob` asks for one sentence on why the outfit suits the occasion (`Prompts::EXPLANATION_SYSTEM` and `explanation_prompt` in `app/services/planner/prompts.rb`). Facts list only the chosen garments, so the unused jacket is never mentioned. The sentence "perfect for a casual and fun date night" is that model output, not a string in the repo. The template fallback ("best available pieces") is the honest version and is only used when the AI call fails.

## Proposed change

Describe the week that was generated. Do not retune outerwear selection, formality chains, or rotation.

1. Add a small note builder, `Planner::LimitedWardrobeNote`, called from `OutfitsController#index`. Inputs: visible garments and this week's recommendations (already loaded as `@recs_by_day`). Slots stay `top`, `bottom`, `outerwear`, and `shoes`.
   - A slot repeats when it has exactly one visible garment and that garment is on every recommendation this week. Name the pieces: "Your only top and bottom — Striped T Shirt and Pink Shorts — are in every outfit this week."
   - A singleton that is missing from one or more outfits must not be in that sentence. For outerwear, add why, using the same rules as the engine (read `OUTERWEAR_EVENTS` and the 60/80 thresholds; do not copy the numbers into the view as a second policy): a jacket is added for work meetings and casual days, and when the forecast is colder than 60°F; it is left off for date night, the gym, and days with no major event when it is milder than that, and whenever it is hotter than 80°F. Name the garment ("Your Nehru jacket is not in these outfits.").
   - Keep the title "Limited wardrobe — expect repeats" only when at least one slot actually repeats. If the only singleton was left off, do not promise repeats of it.
   - "Every outfit" means every recommendation in the week, including a second segment on the same day. A piece on one segment only is not an every-day repeat.
   - If nothing repeats and nothing was left off, render no banner.

2. In `_small_wardrobe_banner.html.erb`, render that note. Put `whitespace-nowrap` on the existing "Add more items" link so the three words wrap as one unit. Keep the label. The phrase is short enough to fit at 375px; the bug is the break inside the anchor, not the length of the label.

3. Stop the date-night sentence from endorsing a fallback the wardrobe could not dress up. When no garment in the occasion's first formality tier existed, `explanation_prompt` should say the outfit is the best available casual option and must not call it perfect or ideal for the occasion. Leave the "Date night" calendar label as it is. Do not add this constraint when a preferred-tier piece was available and chosen. The template fallback can stay as it is.

## Files to touch

- `app/controllers/outfits_controller.rb` — pass recommendations into the note; stop treating count == 1 as "appears every day."
- `app/services/planner/limited_wardrobe_note.rb` — new. Repeating slots vs left-out slots, plus the outerwear reason.
- `app/views/outfits/_small_wardrobe_banner.html.erb` — new copy and `whitespace-nowrap` on the link.
- `app/views/outfits/index.html.erb` — show the banner only when the note has something true to say.
- `app/services/planner/prompts.rb` — fallback constraint on the explanation prompt.
- `spec/services/planner/limited_wardrobe_note_spec.rb` — new.
- `spec/requests/outfits_banner_spec.rb` — new request coverage for the reported closet.
- `spec/services/planner/recommendation_engine_edge_cases_spec.rb` — unstubbed examples for the event-type and temperature gates, so the reason text cannot drift from the engine.
- A prompt spec next to `spec/services/planner/` for the fallback sentence. There is no planner prompts spec today.

No change to `RecommendationEngine#call` selection, `WeekPlanner`, or the day-card event label.

## Risks

- Reason copy that hardcodes 60°F, 80°F, or the event list will go stale. The note should read `OUTERWEAR_EVENTS` and the same comparisons the engine uses.
- Cold forecasts force outerwear onto date night via `.first`, not via `pick_outerwear`. The note must not say date night never includes a jacket.
- A work day above 80°F also omits the jacket. The reason has to mention heat, or a hot work week would still be explained as "date night doesn't wear a jacket."
- Multi-segment days: counting calendar dates instead of recommendations would call a partial day a full repeat.
- The banner counts `garments.visible`. The engine also drops the opposite gender. A singleton the planner cannot wear should be described as unused, not as repeating. Apply that filter in the note or the reported piece can still be wrong for a mismatched gender.
- The formality caveat must key off "no piece in the preferred tier," not "the chosen piece is casual." A real casual date-night outfit, chosen because it was the best smart-casual miss, should not all get the same disclaimer when a dressier option existed.
- `whitespace-nowrap` on a longer future label could overflow a 320px screen. "Add more items" does not.

## Test plan

- Request: one visible top, one bottom, one outerwear (named jacket). Monday `none`, Tuesday `date_night`. Both recommendations are tee + shorts with no outerwear. The banner names the top and bottom as the pieces in every outfit, says the jacket is not in these outfits, and does not contain "will appear every day" applied to outerwear. The link text is still "Add more items" on one `<a>` with `whitespace-nowrap`.
- Request: every recommendation includes that single jacket (work and casual days, or a cold week). The banner may say the jacket repeats. It must not say the jacket was left off.
- Request: two tops and no singleton slots, and outfits that vary. No limited-wardrobe banner.
- Engine, without stubbing `pick_outerwear`: at 72°F, `date_night` and `none` omit the only jacket and `casual` / `work_meeting` include it. At 40°F, `date_night` includes it. At 85°F, `casual` omits it. Existing hot/cold examples stub `pick_outerwear`; these must not.
- Prompt: a date-night outfit whose only bottom is casual shorts gets the fallback instruction. A date-night outfit that used a smart-casual piece does not.
- Run the recommendation-engine specs, including `recommendation_engine_diversity_spec.rb`, and confirm selection is unchanged.
- In the browser, at 1280px and 768px, generate the three-item week and confirm the jacket sentence matches Monday and Tuesday, and "Add more items" stays on one line. Check a 375px width so the nowrap link does not overflow the card.
