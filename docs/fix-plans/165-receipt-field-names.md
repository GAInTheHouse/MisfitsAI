# Issue 165: Receipt review fields do not say which item they belong to

GitHub: [GAInTheHouse/MisfitsAI#165](https://github.com/GAInTheHouse/MisfitsAI/issues/165)

Fix plan only. No application code in this change.

## Problem

When a receipt or a photo produces more than one garment, every row's controls announce the same names. On a two-line Uniqlo order the review shows an Oxford shirt and slim chinos, but tabbing lands on "Include", "Name", "Brand", "Size", "Color", "Category", and "Price" twice. The visual "From:" line is not part of those names. Photo review does the same with two "Add this item" checkboxes, two "Name" fields, and two "Category" fields.

Someone who cannot see which card has focus can edit the chinos while believing they are editing the shirt, then add the wrong one.

Expected accessible names include the item, for example "Include Slim Fit Chinos" and "Name for Oxford Shirt". Each row also needs a heading that a screen reader reaches before that row's fields.

The same partials render in the onboarding closet step (Receipt and Photo tabs) and on the wardrobe Receipt and Photo tabs. Photo library review uses the photo draft partial too.

## Root cause

Ids are already unique. Accessible names are not. A label's accessible name is its text, and that text never includes `draft.name`. Nothing points `aria-labelledby` or `aria-describedby` at the item name or the "From:" line.

`draft.name` is `attrs["name"]` (`app/models/garment_draft.rb` line 33). Both partials already put it on the article as `data-name` (receipt row line 8, photo draft line 6). Cucumber finds a row with that attribute. The fields do not use it.

Receipt row, `app/views/wardrobe/receipts/_row.html.erb`:

| Lines | Control | `id` | Submitted name | Label text |
| --- | --- | --- | --- | --- |
| 3 | — | — | prefix `drafts[<id>]` | — |
| 4 | — | `receipt_draft_<id>_<field>` | — | — |
| 11–14 | Include | `receipt_draft_<id>_selected` | `drafts[<id>][selected]` (`"0"` hidden, `"1"` checkbox) | `Include` |
| 22–23 | Name | `receipt_draft_<id>_name` | `drafts[<id>][name]` | `Name` |
| 26–27 | Brand | `receipt_draft_<id>_brand` | `drafts[<id>][brand]` | `Brand` |
| 30–31 | Size | `receipt_draft_<id>_size` | `drafts[<id>][size]` | `Size` |
| 34–36 | Color | `receipt_draft_<id>_color` | `drafts[<id>][color_primary]` | `Color` |
| 39–41 | Category | `receipt_draft_<id>_category` | `drafts[<id>][category]` | `Category` |
| 44–46 | Price | `receipt_draft_<id>_price` | `drafts[<id>][price]` | `Price` |
| 49–51 | — | — | — | `<p>From: …</p>` when `source_line` is present |

The Include checkbox's label wraps the hidden field and the checkbox (lines 10–15). "Include" is a text node, not a `label_tag`. The "From:" paragraph is after the fields. No input references it.

Photo draft, `app/views/wardrobe/photo_intakes/_draft.html.erb`:

| Lines | Control | `id` | Submitted name | Label text |
| --- | --- | --- | --- | --- |
| 4 | — | — | prefix `drafts[<id>]` | — |
| 9–13 | Add this item | `draft_<id>_selected` | `drafts[<id>][selected]` | `Add this item` |
| 16–17 | Name | `draft_<id>_name` | `drafts[<id>][name]` | `Name` |
| 20–22 | Category | `draft_<id>_category` | `drafts[<id>][category]` | `Category` |

There is no "From:" line on a photo card. Color, formality, and "Please double-check" are badges (lines 24–29), not fields.

The section headings are already one level up, so a row heading should be an `h4`:

- `app/views/wardrobe/receipts/_review.html.erb` line 5: `<h3>Review items from your receipt</h3>`, then one `_row` per draft (lines 14–16) inside `#receipt_review_form`.
- `app/views/wardrobe/photo_intakes/_review.html.erb` line 5: `<h3>Review detected items</h3>`, then one `_draft` per draft (lines 18–20) inside `#draft_review_form`.

`Wardrobe::IntakeBatchesController#draft_edits` (`app/controllers/wardrobe/intake_batches_controller.rb` lines 51–56) keeps only `selected`, `name`, `category`, `brand`, `size`, `color_primary`, and `price`. Receipt commit edits `name`, `brand`, `size`, `color_primary`, `category`, and `price` (`app/services/receipts/commit.rb` line 13). Photo commit edits `name` and `category` (`app/services/wardrobe/photo_intake/commit.rb` line 19). The Color input's name is `color_primary` while its id suffix is `color`. Renaming that key would drop the color on commit.

## Proposed fix

Change label text and add a heading. Leave every `name`, `id`, `form`, and `value` as they are.

In each partial, once:

```erb
<% item_name = draft.name.to_s.strip.presence || "this item" %>
```

Receipt: put `<h4 class="text-sm font-medium"><%= item_name %></h4>` as the first child of the `<article>`, before the Include label. The article is not a flex row, so the heading sits above the checkbox and the grid.

Photo: put the same `h4` as the first child of `div.flex-1`, before the "Add this item" label. Do not make it a sibling of the image in the flex row; the article is `flex` (line 5) and a third flex item would sit beside the photo.

Keep the visible word. Add the item name in the label with `sr-only` (already used in this app). The accessible name then contains the visible word, which is what label-in-name checking expects.

| Visible word | Accessible name |
| --- | --- |
| Include | `Include {item_name}` |
| Add this item | `Add this item {item_name}` |
| Name, Brand, Size, Color, Category, Price | `{Word} for {item_name}` |

Put the leading space inside the span so the words do not run together:

```erb
Include<span class="sr-only"> <%= item_name %></span>
```

```erb
<%= label_tag field_id.("name"), class: "text-xs font-medium" do %>
  Name<span class="sr-only"> for <%= item_name %></span>
<% end %>
```

Same block form for Brand, Size, Color, Category, and Price, and for the photo Name and Category labels. For the photo checkbox, append `<span class="sr-only"> <%= item_name %></span>` inside the existing label, after "Add this item".

Do not set `aria-label` on the inputs. That would replace the label text. Do not point `aria-labelledby` at the heading alone. That would drop "Name" and "Price" from the control. The heading is in addition to the per-control name, not a substitute.

Leave the "From:" `<p>` as supplementary text after the fields. Do not use `source_line` as the heading or inside the labels. It is the raw order line, not the item name.

Leave `data-name="<%= draft.name %>"` on both articles. Row lookup in `features/support/wardrobe_helpers.rb` depends on it.

## Files

Change:

- `app/views/wardrobe/receipts/_row.html.erb`
- `app/views/wardrobe/photo_intakes/_draft.html.erb`

Do not change:

- `app/views/wardrobe/receipts/_review.html.erb` and `app/views/wardrobe/photo_intakes/_review.html.erb` (the `h3` stays; rows own the `h4`)
- `app/controllers/wardrobe/intake_batches_controller.rb`
- `app/services/receipts/commit.rb`, `app/services/wardrobe/photo_intake/commit.rb`, `app/services/wardrobe/draft_edits.rb`
- Input `name` attributes, including `drafts[<id>][color_primary]`
- Input `id`s, the `form="receipt_review_form"` / `form="draft_review_form"` attributes, or the hidden `selected` value `"0"`

## Tests

Extend the request specs. Assert on label text and `name` attributes. Nokogiri text includes the `sr-only` span.

`spec/requests/wardrobe/receipts_spec.rb`, `GET /wardrobe/receipts/:id`, using the existing two-line `receipt_text` (Oxford Shirt White and Slim Fit Chinos Khaki):

- Two `article.receipt-row` elements.
- Each row has an `h4` whose text is that row's `data-name`.
- That row's label texts, squished, include `Include {name}`, `Name for {name}`, `Brand for {name}`, `Size for {name}`, `Color for {name}`, `Category for {name}`, and `Price for {name}`.
- The two Name labels are not the same string.
- Inputs still submit `drafts[<id>][name]`, `[brand]`, `[size]`, `[color_primary]`, `[category]`, `[price]`, and `[selected]`. The color control's id still ends in `_color`.
- `From:` is in a `p`, and that `p` is not inside a `label`.

`spec/requests/wardrobe/photo_intakes_spec.rb`, the ready-batch example that already expects two `article.garment-draft` nodes (`spec/requests/wardrobe/photo_intakes_spec.rb` lines 124–129):

- Each card has an `h4` with that draft's name.
- Label texts include `Add this item {name}`, `Name for {name}`, and `Category for {name}`.
- The two "Add this item" labels differ.
- Inputs still submit `drafts[<id>][selected]`, `[name]`, and `[category]`.

Cucumber locators can stay. They are scoped to one row and use Capybara's smart match (exact text if present, otherwise a substring):

- `features/step_definitions/receipt_steps.rb` line 32: `uncheck("Include")`
- `features/step_definitions/receipt_steps.rb` line 40: `have_field("Price", with: price)`
- `features/step_definitions/photo_intake_steps.rb` line 40: `uncheck("Add this item")`

Those strings remain in the labels. Run `bundle exec cucumber features/receipts/receipts.feature features/wardrobe/photo_intake.feature` to confirm. No step rewrite unless a locator stops matching.

## Risks

- A name edited in the field and not yet submitted leaves the heading and the other labels on the name from the last render. Both rows stay distinct as long as the stored names differ. Do not add a Stimulus controller to rewrite labels while typing.
- On a failed commit the controller reloads the batch (`app/controllers/wardrobe/intake_batches_controller.rb` line 23) inside the lock that rolls back `DraftEdits`. The heading then matches the values shown again. Do not label the row from the rejected params.
- Two drafts with the same name, or a blank name, still share a label. Blank falls back to "this item". Duplicate names are unchanged by this plan. Disambiguating with a row index would need a new local from `_review.html.erb` and is not required for the reported Uniqlo order.
- Names can be 80 characters (`Garment::NAME_MAX_LENGTH`). The extra words are `sr-only`, so the six-column receipt grid keeps the short labels. The visible `h4` can wrap. That is the title of the card.
- Moving the photo `h4` into the flex row beside the image squeezes the card. Keep it in the text column.
- Changing "Add this item" to "Add {name}" removes the substring `uncheck("Add this item")` looks for. Keep those two words.

## Out of scope

- Renaming submitted keys, ids, or the Color id/name mismatch (`color` vs `color_primary`).
- The single "Generate product images" checkbox (`app/views/wardrobe/receipts/_review.html.erb` lines 27–30) and the Select all / Select none buttons.
- Putting `source_line` into the accessible name, or restyling the "From:" line.
- Live-updating labels as the Name field changes.
- Manual add, search, and catalog checkboxes on the closet step. Those are different forms.
- Heading levels above the review `h3`. Onboarding already goes from an `h1` to this `h3`.
