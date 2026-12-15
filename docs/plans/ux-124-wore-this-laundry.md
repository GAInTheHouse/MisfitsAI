# UX #124 — Explain laundry when “I wore this” is clicked

Issue: [GAInTheHouse/MisfitsAI#124](https://github.com/GAInTheHouse/MisfitsAI/issues/124). Page: `/outfits/today` (`today_outfits#show`). Do not change wash limits. Keep the existing undo.

## Problem

On Monday’s outfit (Striped T Shirt + Pink Shorts), “I wore this” turns the button into “Worn ✓ (undo)” and paints a 10px red “In laundry” label under the shirt only. The shorts stay unlabeled. There is no sentence, toast, or link that says the shirt hit its wash limit or what to do next.

That split is real wardrobe behavior, not a partial save. The wardrobe card already shows the missing context as “Clean · 0/1” on the shirt (`app/views/garments/_laundry_controls.html.erb`). Today’s timeline never repeats the count, the limit, or a next step. Laundry feels like a random side effect of a diary button.

The black dot in the left margin is the timeline marker in `app/views/today_outfits/_segment.html.erb` (the absolute dot on `ol.relative` in `show.html.erb`). Leave it. The shirt name wrapping onto its own line is the 64px column (`w-16` + `line-clamp-2`); optional polish, not this fix.

## Root cause

1. One wear is applied to every piece, then laundry is decided per category.

   `PATCH /outfits/:id/wear` → `OutfitWearsController#update` → `OutfitRecommendation#toggle_worn!` → `Garment#record_wear!` for each garment in `garments_in_display_order`.

   `app/models/garment.rb` `record_wear!` increments `wears_since_wash` and sets `laundry_status` to `in_laundry` when `new_since_wash >= effective_wash_threshold`. `effective_wash_threshold` is `wash_threshold` or `DEFAULT_WASH_THRESHOLDS`: top 1, dress 2, bottom 3, outerwear 6, shoes and accessory 10. A starter tee with a nil `wash_threshold` crosses on the first wear (0/1 → 1/1, in laundry). Pink shorts are a bottom, so the same click goes 0/3 → 1/3 and stays `clean`. Undo (`undo_wear!`) reverses that when the count drops back under the limit. `spec/requests/wardrobe/laundry_and_wear_history_spec.rb` locks this: after one confirm, the top is in laundry and the bottom is clean.

2. The timeline redraw hides the reason.

   `button_to` is a Turbo request. `OutfitWearsController#update` replaces only the segment (`turbo_stream.replace` of `today_outfits/segment`) or, without Turbo, redirects to `today_outfits_path` with no `notice`. It never sets `flash` and never `turbo_stream.update("flash", ...)`.

   `app/views/today_outfits/_segment.html.erb` renders “In laundry” only when `garment.in_laundry?`, as `text-[10px]` in `var(--error)`, with no count and no threshold. Clean pieces render nothing. That label was written for planner issue #9 (a slot filled from the laundry because nothing clean fit). Confirming a wear reuses it for a different event: this click just filled the wash limit.

3. A toast pattern already exists and this action does not use it.

   `app/views/layouts/application.html.erb` has `#flash` → `shared/_flash`. Other Turbo actions update that target (`ProfilesController`, `MeasurementsController`, `ApplicationController#handle_application_error`: update, not replace, because the partial has no `#flash` wrapper). `GarmentLaundriesController` does announce “sent to laundry” / “marked clean” for the manual laundry button. The wear action does not.

## Proposed change

Keep `DEFAULT_WASH_THRESHOLDS` and `record_wear!` / `undo_wear!` math. Explain the transition the click already makes.

1. Have `OutfitRecommendation#toggle_worn!` report garments whose `laundry_status` actually flipped during this toggle (clean → in laundry, or in laundry → clean). Compare status on the same in-memory record before and after `record_wear!` / `undo_wear!`. A piece that was already in laundry must not be described as newly sent. `toggle_worn!` has one caller.

2. In `OutfitWearsController#update`, set a notice from those flips and render it with the segment replace:
   - Confirm, shirt crossed, shorts did not: “Striped T Shirt is ready to wash after 1 wear. Pink Shorts is still clean (1 of 3). Undo if you didn’t wear this, or mark the shirt washed in Laundry & wear history.”
   - Confirm, nothing crossed: “Marked as worn. Nothing is due for laundry yet.”
   - Undo that clears the shirt: “Undid that wear. Striped T Shirt is clean again (0 of 1).”
   - HTML (non-Turbo) redirect passes the same `notice`. Turbo appends `turbo_stream.update("flash", partial: "shared/flash")` beside the existing segment replace. Use `flash.now` on the Turbo branch.

3. On the worn segment, replace the bare red label with a readable line under each piece:
   - At or over the limit and in laundry: “In laundry — ready to wash after 1 wear.”
   - Still clean: “Clean · 1/3 wears.”
   - In laundry for another reason (`wears_since_wash` still under the limit, including the #9 “already dirty” case on an unworn card): keep the short “In laundry” flag, and do not claim this click caused it.
   - Unworn, clean pieces stay unlabeled so the timeline does not grow a status row before the click.

   Put one sentence under the garment row when this outfit is worn and any piece is in laundry because it reached its limit, including a link to `wear_history_path` (Mark Washed / Wash All already live there). Leave the “Worn ✓ (undo)” button as it is.

Copy uses the garment name and `effective_wash_threshold`, pluralized. Do not hard-code “shirt” or “1 wear”.

## Files to touch

- `app/models/outfit_recommendation.rb` — return laundry status flips from `toggle_worn!`.
- `app/controllers/outfit_wears_controller.rb` — notice text; Turbo stream updates `#flash` and still replaces the segment.
- `app/models/garment.rb` — a label helper only (`in_laundry?`, `wears_since_wash`, `effective_wash_threshold`). No change to threshold constants or `record_wear!` / `undo_wear!`.
- `app/views/today_outfits/_segment.html.erb` — status line, why-sentence, wear-history link.
- `spec/requests/planner/today_outfits_spec.rb` — Turbo body includes the wash-limit sentence, the shorts’ “still clean” count, and a flash update; undo notice says the top is clean again. Keep the #9 “In laundry” example for a piece that was already dirty before the click.
- `spec/requests/wardrobe/laundry_and_wear_history_spec.rb` — still expects top in laundry and bottom clean after one wear. Assert the new notice if the request follows redirects or checks `flash`.
- `features/wardrobe/laundry_and_wear_history.feature` and `features/step_definitions/laundry_steps.rb` — after “I wore this”, the today page says the top is ready to wash and the bottom is still clean, before the scenario continues to wear history.

No migration. No change to `GarmentLaundriesController` or planner filtering.

## Risks

- `undo_wear!` sets `clean` whenever the decremented count is under the threshold, even if the piece was already `in_laundry` before this wear (manual “To Laundry”, or a #9 dirty fill). Copy must follow the before/after flip, not assume every undo “restores” a threshold crossing. Do not change that undo rule in this UX fix; it would change laundry state beyond the reported bug.
- `record_wear!` returns early when a `GarmentWear` for this outfit already exists, so a repeated confirm must not double-count. Status-delta copy stays empty in that case. `toggle_worn!` still gates on `worn?`.
- Flash must be `turbo_stream.update("flash")`. `replace` removes `#flash` (`ApplicationController#handle_application_error`).
- The same “In laundry” string is the #9 signal on an unworn segment (`spec/requests/planner/today_outfits_spec.rb`, “flags pieces that are in the laundry”). A worn-only sentence must not claim “you just hit the wash limit” for a piece that was dirty when the plan was built.
- Showing “Clean · n/m” on unworn cards would clutter the timeline. Limit that line to worn segments.
- Several outfits can share one garment. The second confirm still increments `wears_since_wash`; a top is already in laundry after the first. The notice should only mention a flip when status changes.
- Name wrapping (`w-16`) and the timeline dot are easy to “fix” while editing `_segment.html.erb`. Leave both unless a separate layout issue asks for them.

## Test plan

- Request: onboarded user, top `wash_threshold` nil, bottom nil, both clean and `wears_since_wash` 0. `PATCH` wear as Turbo. Top `in_laundry` with `wears_since_wash == 1`. Bottom `clean` with `wears_since_wash == 1`. Response includes “ready to wash after 1 wear”, the top’s name, “still clean” with “1 of 3” (or “Clean · 1/3”), `target="flash"`, and “Worn ✓ (undo)”.
- Second `PATCH` (undo): both clean again, top `wears_since_wash` 0, notice says the top is clean again, segment no longer says ready to wash.
- Bottom with `wash_threshold` 1, or a dress at its default of 2 after two wears: the notice names every piece that flipped, not only tops.
- Piece already `in_laundry` before the click: segment may still say “In laundry”; the notice does not say this click sent it.
- Unworn today page for a clean outfit: no wash-limit sentence. Existing #9 spec still sees “In laundry” under a pre-dirtied shirt.
- Non-Turbo `PATCH` redirects to that day’s `/outfits/today` with the same notice in the flash.
- Another user’s outfit still 404s and does not change `worn_at` (`today_outfits_spec.rb`).
- Cucumber laundry scenario still ends with the top in the basket and an empty basket after Mark Washed, and now also sees the explanation on the today page immediately after the click.
- Manual check at 1280px on `/outfits/today`: click “I wore this” on a 0/1 top plus a bottom under its limit; read the sentence and the flash; undo; confirm the shirt returns to clean and the copy leaves with it.
