# UX-123: Laundry & Wear History empty basket

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/123

## Problem

Laundry & Wear History (`/wear_history`, 1280px) promises per-garment wear tracking, then shows three stats and a blank section. With a fresh wardrobe the page is "In laundry 0", "Total wears 0", "Unworn 3", and the heading "Laundry Basket (0)". Nothing below that heading names a garment or says what to do next.

Wardrobe cards show the same data as an unexplained score: "Clean · 0/3" and "0 wears". Reported examples match category defaults: a top at 0/1, a bottom at 0/3, an outerwear piece at 0/6. The history page is where that fraction should be explained, and it is not.

The intro says "wash items in your hamper". The heading says "Laundry Basket".

## Root cause

The page is a laundry basket renderer. The wear-history data is already loaded and then ignored.

- `app/views/wear_histories/show.html.erb` (lines 19–27) loops only `@in_laundry`. An empty collection emits no markup, so there is no empty-state sentence and no garment names.
- The intro on line 5 says "hamper". The heading on line 20 says "Laundry Basket".
- `app/controllers/wear_histories_controller.rb` (`show`, lines 7–11) already assigns `@garments` (every garment, ordered by wear count), `@most_worn`, `@unworn`, and `@recent_wears`. The template uses `@in_laundry` for the list, `@garments` only to sum `wear_count`, and `@unworn` only for the Unworn count. `@most_worn` and `@recent_wears` are never rendered.
- `app/views/garments/_laundry_controls.html.erb` (lines 3–8), included from `app/views/garments/_garment.html.erb`, prints `Clean · wears_since_wash/effective_wash_threshold` and a lifetime `wear_count` with no words for "since last wash" or "wash limit".
- `Garment#effective_wash_threshold` (`app/models/garment.rb` line 59) uses `wash_threshold` when set, otherwise `DEFAULT_WASH_THRESHOLDS` (line 20): top 1, bottom 3, dress 2, outerwear 6, shoes 10, accessory 10. New garments leave `wash_threshold` nil, so the card shows a category default and never says so.
- Items enter the basket two ways, neither of which the empty page mentions: `Garment#record_wear!` (`app/models/garment.rb` lines 63–77) sets `in_laundry` once `wears_since_wash` reaches the threshold, and "To Laundry" calls `Garment#send_to_laundry!` via `GarmentLaundriesController#update`.

Laundry state itself is fine. The blank page is a missing template, not a missing query.

## Proposed change

View and copy only. Do not change `record_wear!`, `mark_washed!`, `send_to_laundry!`, `GarmentLaundriesController`, routes, or the default thresholds.

In `app/views/wear_histories/show.html.erb`:

- Use one name. Change the intro from "hamper" to "laundry basket". Keep the heading "Laundry Basket (N)" so the existing Cucumber step still matches.
- When `@in_laundry` is empty, under that heading show "Nothing in laundry." Say items show up here after an outfit is marked worn and the garment hits its wash limit, or when "To Laundry" is chosen on a wardrobe card. Link back to the wardrobe.
- Add a wardrobe section that lists every `@garments` row: name, Clean or In laundry, `wears_since_wash` / `effective_wash_threshold` labeled as wears since wash versus wash limit, and lifetime wear count. Keep the basket rows and Mark Washed / Wash All when the basket is not empty.
- Give the full-list rows a different DOM id from `dom_id(garment)`. Basket rows must keep `dom_id(garment)` because `features/step_definitions/laundry_steps.rb` scopes "Mark Washed" to that id. A second copy of the same id on this page would make that step ambiguous.
- Leave `@most_worn` and `@recent_wears` unused, or drop those assigns in the same change. Do not add a second empty "recent wears" heading. The issue's required list is garments with status and threshold, which `@garments` already is.

In `app/views/garments/_laundry_controls.html.erb`:

- Label the fraction so it is not a bare score, for example "Clean · 0/3 until wash", plus the existing "0 wears". Keep the button text "To Laundry" and "Mark Washed"; the empty-state sentence should point at those exact labels.

## Files to touch

- `app/views/wear_histories/show.html.erb` — empty basket copy, one name for the basket, full garment list with distinct DOM ids.
- `app/views/garments/_laundry_controls.html.erb` — label the wardrobe counter.
- `app/controllers/wear_histories_controller.rb` — only if dropping the unused `@most_worn` and `@recent_wears` assigns. No new queries.
- `spec/requests/wardrobe/laundry_and_wear_history_spec.rb` — empty wardrobe case, and keep the existing wear / wash-all example.
- `features/wardrobe/laundry_and_wear_history.feature` and `features/step_definitions/laundry_steps.rb` — empty-basket scenario. Keep the assertion for "Laundry Basket (0)".

## Risks

- `spec/requests/wardrobe/laundry_and_wear_history_spec.rb` expects the body to include "Linen Shirt" after that shirt is sent to laundry. Basket rows must stay.
- The Cucumber empty-basket step only checks the heading text "Laundry Basket (0)". Keep that string.
- Duplicate `dom_id(garment)` on the history page would break `within` for "Mark Washed". New list rows need a different id. Wardrobe cards use the same id on a different page, so they do not clash.
- `@unworn` skips `hidden_from_recommendations`; `@garments` does not. List every wardrobe garment so the page explains the cards the user sees. Do not change how the Unworn stat is counted.
- `laundry_controls` is re-rendered by the Turbo Stream in `GarmentLaundriesController#update`. A label change is safe; do not change the partial's locals or the replace target.
- A long wardrobe becomes a long list. Match the existing stacked basket rows. No pagination in this fix.

## Test plan

- Request: signed-in user, three clean garments (top, bottom, outerwear), no wears. `GET /wear_history` is 200 and includes "Nothing in laundry", each garment name, "0/1", "0/3", and "0/6", and does not include "hamper".
- Request: existing example still records a wear, shows "Linen Shirt" on the history page, and wash-all returns the shirt to clean.
- Request or view: the wardrobe card markup includes a wash-limit label (the new "until wash" wording or equivalent), not only "Clean · 0/3".
- Cucumber: "Confirming an outfit moves a single-wear top to laundry and washing restores it" still sees "Laundry Basket (1)", marks the garment washed inside its basket DOM id, then sees "Laundry Basket (0)".
- Add a Cucumber scenario for an unworn wardrobe: the history page names each garment and tells the user to mark an outfit worn or choose "To Laundry".
- Manual at 1280px: wardrobe counters read as a wash limit; an empty history page has a next step; one item in laundry appears in the basket with Mark Washed still working, and again in the full list without a duplicate id.
