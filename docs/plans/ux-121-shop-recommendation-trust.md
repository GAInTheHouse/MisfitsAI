# UX-121: Shop recommendations should match their pictures and the wardrobe

Issue: [GAInTheHouse/MisfitsAI#121](https://github.com/GAInTheHouse/MisfitsAI/issues/121)

Shop (`/shop`, 1280px) shows cards whose drawings, headlines, and reasons disagree with the products and with the closet. Reported closet: 3 pieces (tee, shorts, Nehru jacket) and no shoes.

## Problem

- Sneakers and loafers share one loafer outline. All blazers share one jacket outline.
- The card titled "Minimalist Gold Hoops or Leather Belt" shows a Timex watch and a leather belt, both drawn as a watch.
- Every rationale opens with "Elevates your upcoming date night looks," including the business loafers and the business blazer.
- Empty-shoe copy reads "You currently have no shoes pieces."
- The blazer says "Pairs across your 2 existing pieces" while the wardrobe has 3 items.
- "Last refreshed" is a clock time only (`01:34:07 AM`), with no date and no timezone.

People cannot tell products apart, and the text disagrees with the pictures and the closet, so prices and View Product links are hard to trust.

## Root cause

### One drawing per broad category, and local image paths are ignored

`app/views/shop_recommendations/index.html.erb` only renders an `<img>` when `image_url` starts with `http://` or `https://` (around lines 90–101). Every other URL, including the catalog's `/assets/placeholders/...` paths, calls `shop_category_svg`.

`img_src` (lines 74–85) resolves those `/assets/` paths and is never used. The files the catalog names (`sneakers.png`, `loafers.png`, `blazer.png`, `jewelry.png`, and the other `.png` placeholders) are not in `app/assets/images/placeholders/`. The pipeline only has one JPEG per garment category (`shoes.jpg`, `outerwear.jpg`, `accessory.jpg`, and so on).

Catalog options do not set `"category"`. The helper therefore always receives `rec.category`. `ShopRecommendationsHelper#shop_category_svg` (`app/helpers/shop_recommendations_helper.rb`) has a single branch per category:

- `"shoes"` is a strapped loafer (the strap and vamp lines around the path starting at `M40 116`).
- `"accessory"` is a wristwatch (round face, hands, strap lugs).
- The `else` branch, which outerwear hits, is one blazer.

`script/lib/garment_silhouettes.rb` already draws a distinct `:sneaker` and `:belt`, but the shop helper never calls it. `Shopping::ProductImageFetcher` returns nil without `SERPER_API_KEY` (and on any request error). The stored URL stays the local placeholder, so the page draws the category SVG. An `https` image that fails to load uses the same helper in `onerror`.

### The headline is the catalog string, not the products left on the card

`everyday_accessory` in `app/services/shopping/catalog.rb` has the fixed title "Minimalist Gold Hoops or Leather Belt" and four options: Mejuri hoops (`gender: women`), an Anderson's belt (`unisex`), Madewell hoops (`women`), and a Timex watch (`men`). `sub_category` for the whole gap is `"jewelry"`. The matcher is any accessory.

`Shopping::GapAnalyzer#filter_and_rank_options` drops options whose gender is neither unisex nor the profile gender. A men's profile keeps the belt and the watch and drops both hoop products. `Shopping::RecommendationBuilder` still saves `title: item[:title]` (`app/services/shopping/recommendation_builder.rb`). The title is never rebuilt from the options that survived filtering. "Neutral Trench or Wool Coat" is a different case: its options are all coats, so that "or" matches the card.

### Date night is on every gap, and it is written before the wardrobe sentence

Every entry in `Shopping::Catalog::ITEMS` lists `date_night` in `occasions`, including business loafers (`business_shoes`) and the business blazer (`black_blazer`).

`Shopping::GapAnalyzer#score_gap` appends "Elevates your upcoming date night looks" when that tag is present and `WeekEvent` has at least one `date_night` in `7.days.ago..14.days.from_now`. The work-meeting sentence is inserted only when there are at least two `work_meeting` rows. The wardrobe sentence is appended after both. With a date night and fewer than two work meetings, every rationale starts with the date-night line. The demo week (`Planner::WeekPlanner::DEMO_WEEK`) always includes a date night, and the query also counts date nights from the past seven days.

The `+6` score is applied to every item in that situation, so it does not rank one gap above another. It only changes the sentence.

### "no shoes pieces" is the category slug plus the word "pieces"

The empty-category sentence is:

```ruby
"You currently have no #{item[:category]} pieces in your wardrobe"
```

`Garment::CATEGORIES` uses the plural slug `"shoes"`, so the sentence is "You currently have no shoes pieces in your wardrobe."

### "2 existing pieces" drops the garment in the same category

`pairable_count` counts visible garments whose category is in `Garment::CATEGORIES` minus the gap's category, then forces the result to at least 1. A Nehru jacket is outerwear (photo intake and `Wardrobe::Search::WordLists` both map jacket to `outerwear`). The blazer gap is also `outerwear`. Its matcher still fails unless the jacket is business/formal/smart-casual and black, navy, charcoal, or grey, so the gap stays open, `category_count` is not zero, and the pairing sentence is used. The jacket is then excluded from the count. Tee plus shorts is 2. `@garments.size` is already stored on the recommendation as `context_signals["wardrobe_count"]` and is not what the sentence prints.

### Refresh time drops the date and the zone

`RecommendationBuilder` stores `refreshed_at` as `Time.current.iso8601`, which includes the date and the offset. The index formats it with `"%I:%M:%S %p"` (`app/views/shop_recommendations/index.html.erb`).

Stored recommendations are reused on later visits (`ShopRecommendationsController#index` builds only when none are active). Copy and titles change only after Refresh Recommendations. Drawings are chosen at render time, so an icon fix shows on the next page load.

## Proposed change

1. Draw each product as itself. Pass a shape key on each catalog option (`sneaker`, `loafer`, `blazer`, `belt`, `watch`, `hoops`, and the existing coat/trouser/sweater shapes). Teach `shop_category_svg` (or a replacement `shop_item_svg`) to branch on that key. Use the `:sneaker` and `:belt` geometry already in `GarmentSilhouettes` as the reference for the new SVG paths. When `image_url` is `https`, keep the photo and fall back to that same shape on error. When it is a local path or blank, render the shape directly. Stop pointing options at placeholder PNGs that are not in the asset tree.
2. Make the headline name the products on the card. Split `everyday_accessory` into separate gaps (hoops, belt, watch) with matchers on `sub_category`, and give each gap one title and one product type. Keep a single accessory slot in the top 5 so three new rows do not crowd out shoes and the blazer (`GapAnalyzer::MAX_RECOMMENDATIONS` is 5). Rebuild `title` from the options saved on the recommendation so a gender filter cannot leave a title that names a dropped product.
3. Lead the rationale with the wardrobe fact. Empty category: "You currently have no shoes in your wardrobe" (a label per category slug, so `shoes` is not followed by "pieces"). Otherwise: "Pairs across your #{wardrobe size} existing pieces to unlock new outfits", using `@garments.size`. Delete `pairable_count`.
4. Stop stamping every card with date night. Remove `date_night` from business-formality gaps (blazer, loafers, tailored trousers). Keep a date-night sentence only on a gap whose formality is casual or smart-casual, and place it after the wardrobe sentence. Leave the impact `+6` tied to the same, narrower occasion list so business loafers do not score as date-night pieces. A work-meeting sentence can stay, still only at two or more meetings, and still after the wardrobe sentence.
5. Format last refreshed with the date and the zone, for example `"%b %-d, %Y, %-I:%M %p %Z"`, parsed in `Time.zone`.

No change to planner classification, Serper, or the purchase flow.

## Files to touch

- `app/services/shopping/catalog.rb` — option shape keys, accessory gaps, occasion lists, titles.
- `app/services/shopping/gap_analyzer.rb` — rationale order, piece labels, wardrobe count, occasion copy.
- `app/services/shopping/recommendation_builder.rb` — persist a title that matches saved options.
- `app/helpers/shop_recommendations_helper.rb` — one SVG per shape.
- `app/views/shop_recommendations/index.html.erb` — choose the shape SVG; format the refresh timestamp.
- `spec/services/shopping/gap_analyzer_spec.rb` — gap copy, count, and date-night coverage.
- `spec/services/shopping/recommendation_builder_spec.rb` — title follows filtered options.
- `spec/helpers/shop_recommendations_helper_spec.rb` — new. Sneaker, loafer, belt, and watch markup differ.
- `spec/requests/shop_recommendations_spec.rb` — new. Index shows the wardrobe sentence, distinct drawings, and a dated refresh label.

## Risks

- Narrowing `date_night` changes impact scores, so the five cards on `/shop` can change order. Check a 3-piece closet still shows shoes and the blazer.
- Splitting accessories can surface a watch or belt the previous single card hid. Cap that to one accessory recommendation.
- Active rows keep the old title and rationale until Refresh Recommendations. The request spec should post refresh or call `RecommendationBuilder`.
- Inline SVG stays a static string in the helper. Do not interpolate product names into it.
- Serper thumbnails can still be the wrong product. The shape fallback has to be correct when the photo is missing or broken.
- `pairable_count`'s floor of 1 is load-bearing only for the current sentence. Removing it must not leave a "0 existing pieces" string on a non-empty closet.

## Test plan

- Gap analyzer, closet with a tee (`top`), shorts (`bottom`), and a Nehru jacket (`outerwear`, formality that does not satisfy the blazer matcher):
  - Shoe rationale is "You currently have no shoes in your wardrobe" and does not contain "shoes pieces".
  - Blazer rationale contains "3 existing pieces".
- Same closet plus one `date_night` week event and no second work meeting: business loafer and blazer rationales do not contain "date night". A casual sneaker rationale may mention date night only after the wardrobe sentence.
- Two or more work meetings: the work-meeting sentence is present on the blazer and follows the wardrobe sentence.
- Men's profile: the accessory recommendation title does not contain "Hoops", and its options are a single product type.
- Helper spec: SVG for `sneaker` differs from `loafer`; SVG for `belt` differs from `watch`; `aria-label` names that item.
- Request spec, after refresh: `/shop` renders those labels, the shoe sentence, the count 3, and a "Last refreshed" line that includes a date and a zone abbreviation.
- Existing gap-analyzer and recommendation-builder examples still pass (satisfied blazer stays hidden; dismissed rows stay dismissed).
