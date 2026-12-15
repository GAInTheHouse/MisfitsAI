# UX-120: Duplicate search results and raw retailer titles

Issue: [GAInTheHouse/MisfitsAI#120](https://github.com/GAInTheHouse/MisfitsAI/issues/120)

## Problem

On Wardrobe → Describe item → Search, the query "white oxford shirt" (other filters left at defaults; Formality is already Casual) returns "8 results" at a 1280px viewport. Five of those cards are the same Zalora COS oxford: the same white shirt on a model, each titled "Buy COS COTTON OXFORD SHIRT 2026 Online | ZALORA Philippines", each sourced from `www.zalora.com.ph`. Nothing distinguishes them.

The other titles are the retailer page `<title>`, not a product name. A JCPenney card is cut off mid-word as "Stafford Coolmax All Season Ecomade Oxford Mens Regular Fit Stretch Fab…". The image `alt` is that full page title. The grid looks like more choice than it is, and the labels read like search-engine links, so it is hard to tell what "Add to wardrobe" will save.

Expected: distinct products, with a short product name, the brand when it is known, and the price when it is known. The full page title can stay on hover or as secondary text.

## Root cause

Search is Google Images via SerpAPI (`engine=google_images`). One product page contributes several `images_results` rows: same `title` (the HTML page title), same `link` (the product URL), and different `original` image URLs (gallery shots or CDN variants).

Deduping only compares the image URL, and it runs before the result limit, so those rows each take a slot:

- `app/services/wardrobe/search/image_search.rb` — `ImageSearch#dedupe` (`uniq` on `image_url`, which is `original` or else `thumbnail`). `ImageSearch#search` then copies `result["title"]` through with `.squish` and sets `source_url` from `link`. No name cleaning.
- `app/services/wardrobe/search/filter_and_rank.rb` — `FilterAndRank#call` sorts, then `uniq { image_url }` and `first(limit)` (default 8). Same-page rows have different image URLs, tie on score (the blob is title + link + image URLs), and fill the grid. Page-2 backfill in `ImageSearch#search` only runs when this already-capped list is shorter than the threshold, so duplicates also block a refill with other products.

This was already seen on a live SerpAPI response: `docs/handoff/phase-2.md` (Check 1) notes that results 6–8 shared one title and retailer page with different image URLs, and that dedupe is by image URL. Ranking does not cause it. `WordLists::STOPWORDS` already drops "buy" and "online" from scoring tokens; that never changes the string shown on the card.

The card prints that raw string:

- `app/views/wardrobe/searches/_result.html.erb` — the visible label is `result[:title]` inside `line-clamp-2` (the mid-phrase ellipsis), `data-title` and the image `alt` are the same raw title, and the only secondary line is the source host. The "Add to wardrobe" button posts that title.
- `app/services/wardrobe/search/add_result.rb` — `AddResult#name` stores that posted title, cut to `Garment::NAME_MAX_LENGTH` (80). A picked Zalora row is saved as the SEO title, not a product name.

`Wardrobe::SearchesController#create` does not filter or rename results. The `google_images` payload mapped here has no price field (fixtures and `ImageSearch#search` only keep image, thumbnail, title, and link), so price is absent because it was never read, not because the card hides it.

## Proposed change

Collapse to one card per product before the limit, and show a cleaned name. Keep the highest-scored image for that product (studio shots already score above model shots).

1. **Shared identity helper** (new small object under `app/services/wardrobe/search/`, used by `FilterAndRank`). A row's product key is the `link` with scheme ignored, host downcased, a leading `www.` removed, trailing slash removed, fragment removed, and only tracking params removed (`utm_*`, `gclid`, `fbclid`, `srsltid`, `ved`, `gws_rd`). Keep every other query param so `?sku=` or `?color=` stays distinct. A missing or invalid link has no product key and must not share a bucket with other link-less rows. Image-URL uniqueness stays as it is.

   Also treat two rows as the same item when the raw title is equal (case-insensitive, squished) and the host is equal, but only when that title looks like an SEO page title: it starts with "Buy ", ends with "Online", contains ` | `, or is at least 48 characters. Short titles such as "White shirt" on one shop stay separate.

   In `FilterAndRank#call`, after the score sort and before `first(limit)`, drop a row whose image URL, product key, or SEO title+host key was already kept. `uniq` keeps the first row, which is the best score. Do this inside `FilterAndRank`, not after it returns, so a search that collapses from 8 raw hits to 3 products still falls through to the existing page-2 backfill.

   Leave `ImageSearch#dedupe` as image-URL-only. Collapsing by product URL before scoring would keep Google's first gallery image and throw away a later studio shot that would have ranked higher.

2. **Title cleaner** (new `Wardrobe::Search::ProductTitle`). Apply when `ImageSearch#search` builds each hash, and keep the raw string on the hash as `raw_title`:

   - Drop a final ` | …` segment only when that segment contains no `WordLists::GARMENT_NOUNS` token ("ZALORA Philippines" goes; "Levi's | 501 Jeans" stays).
   - Drop a leading "Buy ".
   - Drop a trailing "Online".
   - Drop a trailing `…` or `...`.
   - Squish. If nothing remains, use the raw title. Do not change case, so "COS" stays "COS". The cleaner must be a no-op on titles that have none of those patterns, and it must not parse HTML.

   "Buy COS COTTON OXFORD SHIRT 2026 Online | ZALORA Philippines" becomes "COS COTTON OXFORD SHIRT 2026". The JCPenney title only loses the ellipsis; `line-clamp-2` may still wrap a genuinely long name, and hover shows the raw title.

3. **Card** (`_result.html.erb`). Visible label, `data-title`, and image `alt` use the cleaned name. Put the raw title on the name element's `title` attribute. Keep the host line. Post the cleaned name as `title` so `AddResult` stores it (still trimmed to 80). Also run `ProductTitle.clean` inside `AddResult#name` so a cached page that still posts the raw SEO title does not become the garment name. Category detection keeps working: the cleaned COS string still contains "shirt".

4. **Cache.** Bump the key in `ImageSearch#call` from `garment-image-search/v1` to `garment-image-search/v2`. The current entry caches the mapped array for 24 hours; without a bump, production keeps serving duplicate raw titles after deploy.

5. **Price and brand.** Do not add a shopping-engine call. If a future payload includes a price string, pass it through and show it; until then the card has no price. Do not guess a brand from the title. The cleaned name keeps a leading brand token ("COS"), and the host line remains the retailer. The form's Brand field is the user's query, not the product's brand, so do not print it on every card.

The result count label in `_results.html.erb` already uses `results.size`, so it becomes the distinct count with no copy change.

## Files to touch

- `app/services/wardrobe/search/filter_and_rank.rb` — collapse by product key and SEO title+host before `first(limit)`.
- `app/services/wardrobe/search/image_search.rb` — cleaned `title`, `raw_title`, cache key `v2`. Leave pre-rank dedupe on image URL only.
- `app/services/wardrobe/search/product_title.rb` — new cleaner.
- `app/services/wardrobe/search/result_identity.rb` — new key helper (name flexible; one shared implementation for both keys).
- `app/views/wardrobe/searches/_result.html.erb` — cleaned label, alt, `data-title`, hover raw title, post cleaned title.
- `app/services/wardrobe/search/add_result.rb` — clean the posted title before the 80-character trim.
- Specs: `spec/services/wardrobe/search/filter_and_rank_spec.rb`, `spec/services/wardrobe/search/image_search_spec.rb`, `spec/services/wardrobe/search/add_result_spec.rb`, `spec/requests/wardrobe/searches_spec.rb`, plus a focused spec for the cleaner and the identity helper.
- `features/wardrobe/search.feature` — one scenario whose mocked rows share a Zalora-style title and product URL but use different `original` URLs, and one SEO title that should display cleaned. Existing scenarios use plain titles and must stay green without edits.

Do not change `docs/handoff/phase-2.md`. That note is the observation, not the fix.

## Risks

- Two different products whose images were both found on one roundup or category URL share `link` and page title, so they collapse to one card. Keeping the highest-scored image is the right bias for this bug; splitting those rows needs a different provider field than we have.
- Stripping too much of the query string would merge SKUs that differ only by `color` or `sku`. Stick to the tracking-param denylist.
- Dropping every ` | ` suffix would shorten real names ("Levi's | 501 Jeans"). The garment-noun check on the last segment is what prevents that. A retailer suffix that itself contains "shirt" would be kept; the hover title still shows the raw string.
- Title+host collapse without the SEO-shape guard would hide distinct short-named products on the same host. Keep the guard.
- `line-clamp-2` still truncates long cleaned names such as the JCPenney oxford. Hover is the raw title, not a second copy of the cleaned name.
- `AddResult` cleaning changes names saved from old forms. It should be idempotent so "Uniqlo Oxford Shirt White" and the 80-character trim spec stay put.
- A missed cache bump leaves duplicates on screen for up to 24 hours. Bump the key in the same change.
- Cleaning must not unescape or strip `<` from titles. The request spec that a title cannot inject HTML has to keep passing.

## Test plan

- `FilterAndRank`: five rows with one product URL, one SEO title, and five different `original` URLs collapse to one row, and that row is the higher-scored image, not merely the first. A sixth product with a different URL remains. Two "White shirt" rows on the same host with different paths both remain. Rows with a blank `link` are not merged with each other. The existing image-URL dedupe and limit examples stay as they are.
- `ProductTitle`: the Zalora string becomes "COS COTTON OXFORD SHIRT 2026"; the JCPenney string only loses the ellipsis; "Uniqlo Men's Oxford Shirt - White" and "Levi's | 501 Jeans" are unchanged; a second pass is a no-op; a title that is only "Buy Online | ZALORA" falls back to the raw string.
- `ImageSearch`: the mapped hash has the cleaned `title` and the original `raw_title`. The cache key uses `v2`. Pre-rank dedupe still does not drop a second image of the same product URL.
- Request spec: posting those five Zalora rows renders one `article.search-result`, the visible text and `alt` are the cleaned name, the host is still `www.zalora.com.ph`, and the raw title is the `title` attribute. The result count is the distinct count. The XSS title spec still sees the raw hostile prefix in `data-title` only if the cleaner does not alter it; if the visible `data-title` is cleaned, point the XSS assertion at the escaped text and the hover attribute.
- `AddResult`: posting the raw Zalora title stores "COS COTTON OXFORD SHIRT 2026" (within 80 characters) and still infers category `top`.
- Cucumber: existing `features/wardrobe/search.feature` scenarios unchanged and green; the new duplicate-URL scenario expects one card and the cleaned name, and picking it adds that cleaned name.
- No live SerpAPI call. Re-run `bundle exec rspec spec/services/wardrobe/search spec/requests/wardrobe/searches_spec.rb` and the search cucumber feature.
