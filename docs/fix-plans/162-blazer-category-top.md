# 162 — Starter blazer is a top, so work outfits have no shirt

GitHub: [GAInTheHouse/MisfitsAI#162](https://github.com/GAInTheHouse/MisfitsAI/issues/162)

Fix plan only. No app change in this commit.

## Problem

`cat-black-blazer` ("Black Blazer") is stored as `category: top`. Onboarding copies that category onto the garment, the wardrobe card badges it "Top", and the outfit planner treats it as the shirt.

The demo week is Monday–Sunday (`Planner::Week.current_start`, `app/services/planner/week.rb` line 8). `Planner::WeekPlanner::DEMO_WEEK` (`app/services/planner/week_planner.rb` lines 7–14) marks Monday, Tuesday, and Thursday (`offsets` 0, 1, 3) as `work_meeting`. Those three days can all wear the blazer in the top slot, with chinos and loafers and nothing underneath. `pick_outerwear` then refuses to layer a real coat, because the top already looks like a blazer.

Among starter items, only the blazer is miscategorized. The denim jacket, puffer, and trench coat are already `outerwear`.

## Root cause

### Catalog

`config/options.yml` line 173:

```yaml
- { id: cat-black-blazer, name: Black Blazer, category: top, color: black, formality: business, sub_category: blazer }
```

The other outer pieces in the same list are already correct (lines 185–187): Denim Jacket and Black Puffer Jacket are `category: outerwear`, `sub_category: jacket`; Beige Trench Coat is `category: outerwear`, `sub_category: coat`. Tees, the hoodie, the oxford, the striped shirt, and the knit sweater are tops, which matches how the planner uses them.

The same file contradicts itself. `search_kinds_by_category` lists "Blazer" under `top` (line 269) and again under `outerwear` (line 274). `Wardrobe::Search::AddResult#category_from_kind` (`app/services/wardrobe/search/add_result.rb` lines 67–71) returns the first matching key, and `top` comes first, so a search kind of Blazer is saved as a top. `sub_category` is the kind (`add_result.rb` line 37), so the row is `category: top`, `sub_category: blazer`.

`Wardrobe::Search::WordLists::CATEGORY_BY_NOUN` (`app/services/wardrobe/search/word_lists.rb` lines 53–58) puts `blazer` on `top` and does not put it on `outerwear`. `jacket` and `coat` are outerwear nouns. A title that only says "blazer" therefore also becomes a top (`add_result.rb` lines 74–76).

Shopping already disagrees with the starter row: `Shopping::Catalog` `gap_key: "black_blazer"` is `category: outerwear`, and its matcher requires `g.category == "outerwear"` (`app/services/shopping/catalog.rb` lines 7–16). A starter blazer does not close that gap.

### Import

Category is copied, not inferred.

- Closet step groups the catalog by `category` (`app/controllers/onboarding/steps_controller.rb` line 149; `app/views/onboarding/_step_2.html.erb` lines 80–83), so the blazer is offered under Tops.
- Review does not submit category. `reviewed_items` permits `id`, `name`, `color`, `size`, `formality`, `seasonality` only (`steps_controller.rb` lines 73–75). `build_items` merges that row onto the catalog hash (lines 123–129), so `category: top` and `sub_category: blazer` survive.
- `Wardrobe::StarterImport` (`app/services/wardrobe/starter_import.rb` lines 15–20) passes the items to `Wardrobe::AddGarments`.
- `AddGarments#attributes_for` (`app/services/wardrobe/add_garments.rb` lines 47–55) writes `category` through `ITEM_FIELDS` and sets `source` to `starter`. There is no catalog id column on `garments` (`db/schema.rb` lines 125–142).
- The wardrobe badge is `garment.category` humanized (`app/views/garments/_garment.html.erb` line 21; `GarmentsHelper#garment_category_label`, `app/helpers/garments_helper.rb` lines 18–19). "Top" is that string, not a separate label.

Onboarding then builds the week (`steps_controller.rb` lines 86–89): `WeekPlanner.ensure_week!`, `apply_demo_week!`, `generate!`.

### Planner

`top?` is only `category == "top"` and not a bottom subcategory (`app/services/planner/recommendation_engine.rb` lines 127–128). `sub_category: blazer` does not disqualify it. `TOP_SUBCATEGORIES` includes `blazer` (line 6) only so a bottom that was mis-tagged `blazer` is not chosen as pants (`bottom?`, lines 131–132). Removing `blazer` from that list would not free the shirt slot.

Work meetings use formality tiers `formal`/`business`, then `smart_casual` (lines 11–12). Casual is not in the chain. `pick` returns the first tier that has a garment, and `allow_reuse` (default true) reuses a garment already used this week before it considers the next tier (`pick` lines 239–247, `pick_from` lines 252–261).

Starter formality, from the same YAML:

| Item | Formality | Work top? |
| --- | --- | --- |
| Black Blazer | business | Yes, first tier |
| White Oxford Shirt | business | Yes, first tier |
| Striped Button-down, Knit Sweater | smart_casual | Only if the business tier is empty |
| White T-shirt, Black T-shirt, Gray Hoodie | casual | Never (hoodie is also in `EXCLUDED_SUBCATEGORIES["work_meeting"]`, line 20) |

Sort order prefers a non-blazer when week counts match. The work tiebreak is `structured_jacket?(g) ? 1 : 0` (line 76), and `sort_by!` is ascending (lines 233–237), so a business oxford beats the blazer on a tie. `week_counts` is a stronger key and is incremented for the chosen top (line 95).

So:

- Blazer is the only business top (tee and/or smart-casual shirts also in the closet): Monday, Tuesday, and Thursday all reuse the blazer. The tee never competes. The smart-casual shirts never compete, because the business tier still has a reusable piece. This is the all-three-days outfit in the issue.
- Oxford is also selected: Monday oxford, Tuesday blazer (its week count is lower), Thursday oxford. Tuesday is still a blazer with no shirt. The oxford is not unused in this closet.

`structured_jacket?` matches the blazer name and subcategory (lines 147–151). `pick_outerwear` returns nil when the top matches `STRUCTURED_TOP_RE`, which includes `blazer` (lines 40 and 281–283). The blazer occupies the shirt slot and blocks a coat. The cold-weather fallback (lines 98–101) only adds `category == "outerwear"`, so it cannot substitute a shirt either.

Bottoms and shoes are separate picks. Khaki Chinos and Brown Loafers are both `smart_casual`. Black Dress Pants (`business`) would beat the chinos if they were in the closet. The reported "Slim Fit Chinos Khaki" string is the receipt-parser example, not the starter name "Khaki Chinos". The missing shirt does not depend on that label.

`OutfitRecommendation` stores the blazer on `top_id`. Display order is outerwear, top, dress, bottom, shoes (`app/models/outfit_recommendation.rb` line 19). Explanations describe whatever was saved (`app/jobs/planner/explain_outfit_job.rb`); they are not a second categorizer.

## Proposed fix

### 1. Catalog

In `config/options.yml` line 173, set `cat-black-blazer` to `category: outerwear`. Keep `sub_category: blazer`, `formality: business`, and the name. Do not change the denim jacket, puffer, or trench.

In `search_kinds_by_category`, remove "Blazer" from the `top` list (line 269) and keep the `outerwear` entry (line 274), so `category_from_kind` resolves Blazer to outerwear.

In `CATEGORY_BY_NOUN`, move `blazer` from `top` to `outerwear` (`word_lists.rb` lines 54–58). Leave `jacket` and `coat` where they are.

No view change. Step 2 groups by category, and the badge reads `garment.category`, so new imports show under Outerwear and badge "Outerwear".

### 2. Planner rule

Outerwear must not fill the top slot, including a row that is still `category: top`.

In `RecommendationEngine#top?`, reject a garment when either of these is true:

- `category == "outerwear"` (already implied by the `category == "top"` check; keep that check)
- it is a blazer: `normalize(sub_category) == "blazer"`, or the name matches `\bblazer\b`

Do not reuse `structured_jacket?` for this rejection. That helper also matches "suit jacket", and `spec/services/planner/recommendation_engine_edge_cases_spec.rb` lines 164–174 expects "Navy Suit, Jacket" to stay the top while a separate coat is the outerwear.

`pick_outerwear` (lines 285–296) and the cold-weather fallback (line 101) today require `category == "outerwear"`. Extend both to the same blazer predicate, so a leftover `category: top` blazer is layered over a shirt instead of disappearing from the outfit. A real shirt still wins `top?`. `STRUCTURED_TOP_RE` then does not see a blazer-as-top, so the blazer can occupy `outerwear`.

Do not pull casual tees into the work chain, and do not reuse smart-casual shirts ahead of a business shirt. That formality order is existing policy.

After this change, a closet with the oxford and the blazer wears the oxford as the top on work days and the blazer as outerwear. A closet with only the blazer and a casual tee has no work top (`missing_top` on `app/views/outfits/_day_card.html.erb` lines 9 and 28–29) and may still show the blazer as outerwear. That is the honest result: there is no work shirt.

### 3. Existing rows: migrate

Do not leave existing rows as tops. The badge, placeholder (`Garment#placeholder_asset`, `app/models/garment.rb` line 103; `app/assets/images/placeholders/outerwear.jpg` already exists), default wash interval, shopping matcher, and outerwear slot all read `garments.category`. A planner exclusion alone leaves the card badged "Top". `effective_wash_threshold` is 1 for a top and 6 for outerwear when `wash_threshold` is nil (`garment.rb` lines 20 and 59). Moving a blazer to outerwear is the right laundry interval; do not also rewrite `laundry_status`.

There is no catalog id. Update rows where `category = 'top'` and either `sub_category = 'blazer'` or the name matches `\yblazer\y` (case insensitive). Set `category = 'outerwear'`. Do not limit the update to `source = 'starter'`: search and photo intake can write the same shape, and a starter row can be renamed. Skip rows that are already `outerwear`.

Do not rewrite `outfit_recommendations` in the migration. Worn days are history. Unworn days keep `top_id` on the blazer until the next `Planner::WeekPlanner.generate!`, which already skips dates with `worn_at` set (`week_planner.rb` lines 50–51 and 67). Do not call `generate!` from the migration (it enqueues `ExplainOutfitJob`).

## Files

- `config/options.yml` — starter blazer category; drop "Blazer" from the top search kinds
- `app/services/wardrobe/search/word_lists.rb` — noun `blazer` maps to outerwear
- `app/services/planner/recommendation_engine.rb` — `top?` rejects a blazer; outerwear picking accepts a blazer that is still stored as a top
- `db/migrate/*_recategorize_blazers_as_outerwear.rb` — data update described above
- Specs listed below

No change to onboarding views, `StarterImport`, or `AddGarments`. They already persist the catalog category.

## Tests

- `spec/infrastructure/test_harness_spec.rb` lines 32–37 only checks that starter categories are in `Garment::CATEGORIES`. `outerwear` already passes. Add an example that `cat-black-blazer` is `outerwear` and that the denim jacket, puffer, and trench stay `outerwear`.
- `spec/services/wardrobe/starter_import_spec.rb` imports every catalog entry (lines 46–48) but does not assert the blazer's category. Add an example that importing `cat-black-blazer` saves `category: outerwear`, `sub_category: blazer`, `source: starter`.
- `spec/services/wardrobe/search/add_result_spec.rb` already expects a kind to set category (Chelsea boots → shoes, around line 45). Add: kind `"Blazer"` and a title containing "blazer" with no category both save `outerwear`.
- `spec/services/planner/recommendation_engine_edge_cases_spec.rb`:
  - New: business oxford (`category: top`) plus Black Blazer (`category: outerwear` or `category: top`, `sub_category: blazer`), three `work_meeting` days. Every day the top is the oxford and the outerwear is the blazer. The blazer is never `top`.
  - New: only the blazer plus a casual tee, one `work_meeting`. `top` is nil. Outerwear may be the blazer.
  - Keep "does not stack a blazer on a structured jacket" (lines 164–174): "Navy Suit, Jacket" stays the top.
- Migration spec: a `top` / `blazer` row and a `top` whose name is "Black Blazer" become `outerwear`; a tee does not; an already-`outerwear` jacket does not change.
- `spec/services/shopping/gap_analyzer_spec.rb` lines 15–26: a black business blazer closes `black_blazer` only when `category` is `outerwear`. After the migration, a former starter blazer should close it. No need to change the matcher.

## Risks

- Already generated weeks still show the blazer in the top slot until something calls `generate!` again. Regenerating is safe for worn days; this plan does not do it automatically.
- If the only work-appropriate shirt is one business oxford, Monday, Tuesday, and Thursday still repeat that shirt. See Out of scope.
- The name regex can match an oddly named top ("Blazer Tee"). `sub_category: blazer` is the reliable key; the name clause is only for rows whose subcategory was cleared. Prefer updating both, and keep the predicate the same in the planner.
- Default washes-before-laundry goes from 1 to 6 for migrated rows that have a nil `wash_threshold`. Intended. Do not reset `wears_since_wash` or `laundry_status`.
- A work day whose closet has the blazer and only casual tops will show the missing-top banner plus the blazer as outerwear. Explanation copy can still praise that incomplete outfit. That copy bug is issue #117, not this change.
- Photo intake can still emit a blazer as a top, because the prompt lists blazer under Tops. The migration and the planner predicate cover those rows when `sub_category` or the name says blazer. This plan does not edit the prompt.

## Out of scope

- Issue #117 (past first week, "still generating" intro, gym copy that calls the outfit uncomfortable and still recommends it, missing-slot banner plus a paragraph that praises the incomplete look, generated shoes the user does not own). Overlap only: #117's work cards also describe a jacket with no top and bottom. #162's cause is the starter blazer occupying the top slot. Do not change gym copy, week dates, or explanation prompts here.
- Varying shirts across formality tiers. `pick` reuses the business tier before it looks at `smart_casual`, so one oxford is worn on every work day even after the blazer is outerwear. The issue's "vary the shirt" suggestion is a separate planner change.
- Casual tees on work days. They are outside `FORMALITY_CHAINS["work_meeting"]` on purpose.
- Reclassifying starter jackets. They are already outerwear.
- `app/services/wardrobe/photo_intake/prompts.rb` lines 5 and 11–16. The file says the prompt wording must stay exact, and it lists blazer under Tops and jacket under Other. Leave it.
- Rewriting historical `outfit_recommendations` slot ids, or enqueueing a regen during deploy.
