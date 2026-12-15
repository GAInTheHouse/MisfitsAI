# 176 — Receipt prices have no currency

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/176

Fix plan only. No application code in this change.

## Problem

Receipt review shows each price as a bare number. Pasting a line such as `Oxford Shirt White M $39.90` stores 3990 cents and fills the Price field with `39.90`. The label is “Price”. Nothing in the field says dollars. The same happens for `$49.90`. The raw line is still printed underneath as “From: Oxford Shirt White M $39.90”, so the symbol survives only as provenance text.

A price is how someone recognizes the right line. `39.90` can be dollars, another currency, or a misread.

## Root cause

Currency is not stored. The parser turns `$39.90` into a float, intake stores integer cents, and the review field prints those cents with two decimals. `source_line` keeps the original characters, including `$`, and is not a currency field.

- `app/services/receipts/text_parser.rb:33` — `PRICE_RE` is `/(?:usd\s*)?\$\s*(\d{1,4}(?:[.,]\d{2})?)/i`. Capture group 1 is the number. The `$` and the optional `usd` prefix are not captured.
- `app/services/receipts/text_parser.rb:34` — `ALT_PRICE_RE` is a bare decimal (`\b(\d{1,4}[.,]\d{2})\b`) with no currency.
- `app/services/receipts/text_parser.rb:125-128` — `price_in` returns `raw.tr(",", ".").to_f.round(2)`. For `$39.90` that is `39.9`. Which pattern matched is discarded.
- `app/services/receipts/text_parser.rb:99` and `:105-109` — the item hash stores `"price"` as that float. The documented keys (`:6-7`) have no currency.
- `spec/services/receipts/text_parser_spec.rb:67-69` — `"Wool scarf USD 25.00"` is asserted as price `25.0`. That line does not match `PRICE_RE`, because the `usd` group only sits in front of a required `$`. `ALT_PRICE_RE` takes `25.00` and the word `USD` is dropped.
- `app/services/receipts/intake.rb:4-6` and `:40-49` — `draft_attrs` writes `"price_cents" => (item["price"] * 100).round` (3990) plus `source_line`. No currency key. Draft attrs are jsonb (`db/schema.rb:99`), so a new key needs no migration.
- `app/services/receipts/vision_parser.rb:29` and `:34-36` — a photo price is a number, and `source_line` is `nil`. `app/services/receipts/prompts.rb:4` freezes the prompt wording. `prompts.rb:25` types `price` as `NUMBER` and has no currency property.
- `app/views/wardrobe/receipts/_row.html.erb:5` — `format("%.2f", draft.attrs["price_cents"] / 100.0)` produces `39.90`.
- `app/views/wardrobe/receipts/_row.html.erb:44-46` — that string is the Price input value. The label is the word “Price”.
- `app/views/wardrobe/receipts/_row.html.erb:49-51` — “From:” prints `source_line`, which still contains `$39.90`.
- `app/services/receipts/commit.rb:13-14` and `:50-56` — an edited price may start with `$`, then only cents are saved. `commit.rb:46-47` writes `fit_notes` as `Receipt price: $%.2f` for every priced row.
- `db/schema.rb:140` and `app/models/garment.rb:41` — a garment has `price_cents` and no currency column. `app/models/garment_draft.rb:13-16` lists `price_cents` in `GARMENT_KEYS`. `garment_attributes` (`:36-38`) copies only those keys, so a draft-only currency key does not reach the garment.

Shop recommendations already format money with `number_to_currency` because each catalog option stores `"currency" => "USD"` beside `price_cents` (`app/views/shop_recommendations/index.html.erb:107-109`, `app/services/shopping/catalog.rb`). Receipt drafts have no equivalent key. Calling `number_to_currency` on every receipt price would print `$` for bare decimals and for vision prices too.

## Proposed fix

Store an ISO currency code on the draft, and prefix `$` in the Price field only when that code is `USD`.

The parser must keep the marker that identified the amount, not only the digits:

- A `PRICE_RE` match (`$`, with or without `usd` immediately before it) → `"currency" => "USD"`. This is the pasted line in the issue: `Oxford Shirt White M $39.90`.
- A price taken by `ALT_PRICE_RE` on a line that contains a whole-word `usd` (`USD 25.00`, which misses `PRICE_RE` today) → `"USD"` as well. Keep that token, or the word USD is discarded the same way `$` is.
- `ALT_PRICE_RE` with no dollar marker (`25,50`) → omit currency. Leave the field as `25.50`.

`price_in` should return the float and the code. The item hash gains `"currency"`. The numeric `"price"` stays a float so confidence, dedupe, and cent math stay the same. `Intake#draft_attrs` copies `"currency" => "USD"` only when the parser set it. Update the key lists in the `TextParser` and `Intake` comments.

In `_row.html.erb`, when `draft.attrs["currency"] == "USD"`, set the input to `"$" + format("%.2f", cents / 100.0)` so the Oxford field reads `$39.90`. Otherwise keep `format("%.2f", ...)`. Leave the label as “Price”. `Commit::PRICE_RE` already accepts an optional leading `$`, so submitting `$39.90` still becomes 3990 cents. `EDITABLE` does not include `currency`, and a failed commit rolls back before re-rendering the review (`app/controllers/wardrobe/intake_batches_controller.rb:21-24`), so the stored code is still there. No commit-path change is required for this screen.

Do not add `currency` to `GarmentDraft::GARMENT_KEYS`. Do not read `$` back out of `source_line` at render time: vision rows set `source_line` to `nil`, and that line is not the value the user can edit.

Drafts saved before this change have no `currency` key. They keep the bare number.

## Files

- `app/services/receipts/text_parser.rb` — return `"currency"` from the price match; keep the `$` / `usd` marker.
- `app/services/receipts/intake.rb` — copy `"currency"` onto draft attrs when present.
- `app/views/wardrobe/receipts/_row.html.erb` — prefix `$` when `attrs["currency"]` is `USD`.
- `spec/services/receipts/text_parser_spec.rb` — expect the code on dollar lines and its absence on a bare decimal.
- `spec/requests/wardrobe/receipts_spec.rb` — expect `currency` on the Oxford draft and `$39.90` in the review field.

## Tests

`spec/services/receipts/text_parser_spec.rb`:

- The full-hash example (`:14-19`) must gain `"currency" => "USD"` on both `$39.90` and `$49.90` items. `price` stays `39.9` and `49.9`. `source_line` stays `Oxford Shirt White M $39.90`.
- `"Wool scarf USD 25.00"` (`:68`) keeps `price` `25.0` and gains `"currency" => "USD"`.
- `"Wool scarf 25,50"` (`:69`) keeps `price` `25.5` and has no `"currency"` key (or `nil`).
- A `$` line such as `"Graphic tee $120"` gains `"currency" => "USD"` without changing confidence.

`spec/requests/wardrobe/receipts_spec.rb`:

- The paste example (`:9`, `:40-42`) includes `"currency" => "USD"` next to `price_cents` 3990 and 4990.
- `GET /wardrobe/receipts/:id` after that paste: the Oxford price input value is `$39.90`, and the chinos input is `$49.90`. The “From:” line still contains `$39.90`.
- Paste a bare decimal item (the existing `"Coffee 3.50"` row is a whole-number price and will not fill Price; use a `25.50` garment line). Its price input is `25.50` and the value does not start with `$`. Its draft attrs have `price_cents` and no `currency`.

Leave `spec/services/receipts/commit_spec.rb` behavior as it is: `$39.90` still commits to `price_cents` 3990 and `fit_notes` `"Receipt price: $39.90"`. `spec/services/receipts/vision_parser_spec.rb` slices `name`, `price`, and `needs_confirmation` and should stay green because vision items gain no currency key. `spec/models/garment_draft_spec.rb:110-113` stays green because `currency` is not a garment column.

## Risks

- Prefixing `$` on every `price_cents` value would mark bare decimals and vision prices as dollars. The prefix has to follow the stored code.
- `£` and `€` are not dollar markers. `ALT_PRICE_RE` still captures the number (a symbol is a non-word boundary), so those rows stay unmarked and display as bare cents. That matches “show the currency the parser actually kept.”
- After “Add selected”, `fit_notes` is still `Receipt price: $39.90` for every priced garment, including a bare decimal (`commit.rb:47`, design doc 6.12). The review field is fixed; the saved note still assumes dollars.
- Dedupe (`text_parser.rb:78`) is name plus the price float. Two lines with the same name and amount in different currencies still collapse to one item.
- A draft written before this change has no `currency` key, so its Price field stays bare. No backfill.
- Widening `PRICE_RE` carelessly can pull size digits back into the price. The existing size strip (`text_parser.rb:118-122`) depends on the same regexes. Dollar lines in `text_parser_spec.rb` (`$39.90` must not become size `39`) have to keep passing.

## Out of scope

- A `garments.currency` column, closet price display, and cost-per-wear. The review bug is the draft field.
- Changing the `fit_notes` sentence. It is specified as `Receipt price: $%.2f`.
- The vision prompt and `RECEIPT_SCHEMA`. The prompt wording is frozen, and a photo has no currency to keep. Vision prices stay bare numbers.
- Parsing `£`, `€`, or other ISO codes.
- Shopping catalog currency. Those options already store `"currency" => "USD"`.
- Reconstructing the symbol by scanning `source_line` in the view.
