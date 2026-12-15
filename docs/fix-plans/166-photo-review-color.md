# 166 — Photo review cannot correct color or formality

GitHub: [GAInTheHouse/MisfitsAI#166](https://github.com/GAInTheHouse/MisfitsAI/issues/166)

## Problem

After a photo is analyzed, “Review detected items” lets you change the name and category only. Color and formality render as unlabeled badges (`black`, `Casual`). A wrong guess — for example “light gray” on chinos from a purple-lit photo — cannot be fixed before the item is added, so the wardrobe and later outfit copy keep the bad values.

The same card is the onboarding closet Photo tab, the wardrobe photo intake, and a photo-of-you library batch. Receipt review already has a labeled Color field.

## Root cause

The card never posts color or formality, and the photo commit would drop those keys if it did.

`app/views/wardrobe/photo_intakes/_draft.html.erb` edits only name and category. Both inputs use `form="draft_review_form"` and the param prefix `drafts[<id>]`:

- Name: lines 15–18, `drafts[<id>][name]`
- Category: lines 19–23, `drafts[<id>][category]`
- Color and formality: lines 24–27, badges from `draft.attrs["color_primary"]` and `draft.attrs["formality"]` (formality passed through `garment_option_label`). They are not inputs.
- The “Please double-check” badge (lines 27–29) is separate and should stay.

`app/views/wardrobe/photo_intakes/_review.html.erb` line 16 posts that form to `commit_wardrobe_intake_batch_path`. `Wardrobe::IntakeBatchesController#commit` (lines 13–15) sends photo and library batches (`keeps_draft_image?`, lines 46–47) to `Wardrobe::PhotoIntake::Commit`.

Two filters sit in front of the save:

1. `IntakeBatchesController#draft_edits` (lines 51–56) keeps only `selected`, `name`, `category`, `brand`, `size`, `color_primary`, and `price`. `color_primary` is already allowed (receipts use it). `formality` is stripped here.
2. `Wardrobe::PhotoIntake::Commit::EDITABLE` is `%w[name category]` (`app/services/wardrobe/photo_intake/commit.rb` line 19; the call comment on line 7 lists the same keys). `DraftEdits.apply` (`app/services/wardrobe/draft_edits.rb` lines 20–23) merges only `fields` into `draft.attrs`. A posted `color_primary` never reaches the draft.

The garment is then built from whatever attrs remain. `GarmentDraft::GARMENT_KEYS` (lines 15–16) and `garment_attributes` (lines 36–38) already copy `color_primary` and `formality` onto the garment (`commit.rb` lines 37–38). Detection writes both (`app/services/wardrobe/photo_intake/mapper.rb` lines 41 and 46). The gap is the review edit, not the column mapping.

Receipt rows are the color control to copy. `app/views/wardrobe/receipts/_row.html.erb` lines 33–36 is a labeled text field `drafts[<id>][color_primary]`. `Receipts::Commit::EDITABLE` includes `color_primary` and downcases it (`app/services/receipts/commit.rb` lines 13 and 31). Receipt review has no formality field. Formality options already exist as `config/options.yml` `formality` (keys match `Garment::FORMALITIES`) and `garment_select_options(:formality)` (`app/helpers/garments_helper.rb` lines 34–36), used by the manual garment form.

`Garment` downcases `color_primary` on assign (`app/models/garment.rb` line 28) and rejects a formality outside `casual`, `smart_casual`, `business`, `formal` (line 38). `DraftEdits` turns a blank into `nil` (line 20).

`Wardrobe::DraftsController#update` (lines 11–12) also permits only `selected`, `name`, and `category`. The review form does not submit there; commit is the path that adds the item. Keep that PATCH in step with the commit fields so the two writers do not diverge.

## Proposed fix

Replace the color and formality badges with labeled fields on the same review form. Keep the “Please double-check” badge. Param names must be the attr keys the commit merges, not display labels.

On `app/views/wardrobe/photo_intakes/_draft.html.erb`, after Category:

- **Color.** Label “Color”, id `draft_<id>_color`, `text_field_tag` named `drafts[<id>][color_primary]`, value `draft.attrs["color_primary"]`, `form: "draft_review_form"`, class `input`. Match the receipt row: free text, so a value like “light gray” can be typed. Do not limit it to `search_colors`.
- **Formality.** Label “Formality”, id `draft_<id>_formality`, `select_tag` named `drafts[<id>][formality]`, options from `garment_select_options(:formality)`, selected `draft.attrs["formality"]`, same form and class. Include a blank option (for example “Unknown”). Without it, a draft whose formality is nil would submit the first option, `casual`, and overwrite the guess.

Then let those params survive both filters and land on the garment:

- Add `formality` to the `fields` list in `IntakeBatchesController#draft_edits`. Leave `color_primary` as it is. Do not add photo-only keys to `Receipts::Commit::EDITABLE`.
- Change `Wardrobe::PhotoIntake::Commit::EDITABLE` to `%w[name category color_primary formality]` and update the call comment on line 7.
- In that commit, pass a block to `DraftEdits.apply` that downcases `color_primary` when the key is present, the same way `Receipts::Commit` does. `Garment` would downcase the column anyway; doing it here keeps the committed draft attrs and the garment in agreement. Leave formality as the select key. A value outside `Garment::FORMALITIES` should keep failing `Garment.create!` inside the batch lock so the whole commit rolls back, which is how a bad category already behaves.
- In `DraftsController#update`, permit `color_primary` and `formality` and merge them into `attrs` with the same squish (and downcase for color). This is not what the review button posts; it keeps the lone-draft PATCH from ignoring the new fields.

No mapper, prompt, or image-job change. The detected values stay the field defaults.

## Files

- `app/views/wardrobe/photo_intakes/_draft.html.erb` — labeled Color and Formality inputs; drop those two badges only.
- `app/controllers/wardrobe/intake_batches_controller.rb` — allow `formality` in `draft_edits`.
- `app/services/wardrobe/photo_intake/commit.rb` — accept and downcase-save `color_primary`; accept `formality`.
- `app/controllers/wardrobe/drafts_controller.rb` — same two attrs on the standalone PATCH.
- `spec/requests/wardrobe/photo_intakes_spec.rb` — review markup and commit coverage below.

## Tests

Extend `spec/requests/wardrobe/photo_intakes_spec.rb`:

- GET a ready batch: each `.garment-draft` has a label “Color” bound to an input named `drafts[<id>][color_primary]`, and a label “Formality” bound to a select named `drafts[<id>][formality]` whose selected option is the draft’s formality key. “Please double-check” still renders when `needs_confirmation` is set. A draft with no formality renders the blank option selected, not Casual.
- POST commit with `color_primary: "Light Gray"` and `formality: "business"` on a selected draft. The created photo garment has `color_primary: "light gray"` and `formality: "business"`. The committed draft’s attrs match those saved values.
- POST a blank color and a blank formality. The garment stores nil for both, instead of keeping the detected guess.
- POST `formality: "fancy"`. The response is 422, no garment is created, and the drafts stay `ready` (same rollback as an empty name).
- PATCH `/wardrobe/drafts/:id` with `color_primary` and `formality` updates those attrs. The existing name/category example still passes.

Receipt commit specs should stay green: `formality` in the shared allowlist is ignored because `Receipts::Commit::EDITABLE` does not list it.

## Risks

- A formality select without a blank option silently saves `casual` when detection left formality nil.
- The select must submit the key (`smart_casual`), not the label (`Smart casual`), or `Garment` rejects the commit and nothing in the batch is added.
- Downcase belongs in the photo commit block. Skipping it still stores a downcased garment column, but the draft attrs would keep the typed casing.
- Adding `formality` to `draft_edits` does not give receipts a formality field. Receipt commit never copies that key.
- Correcting color or formality does not regenerate the product image already made from the original guess. The wardrobe attributes change; the picture can still show the old color.
- Library batches (photos of you) share this card and `PhotoIntake::Commit`, so they gain the same fields. That matches the issue, which includes clothes found on a photo of the person.

## Out of scope

- Receipt field accessible names (#165).
- A formality control on receipt review.
- Seasonality, brand, size, pattern, or other draft attrs on the photo card.
- Changing extraction prompts or `Wardrobe::PhotoIntake::Mapper`.
- Regenerating a draft or garment image after the color is corrected.
