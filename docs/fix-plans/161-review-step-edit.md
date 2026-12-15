# Fix plan: Review step can edit saved garments (#161)

Onboarding step index 3 is the screen labeled “Step 4 of 6” (`app/views/onboarding/show.html.erb` line 12 renders `Step <%= @step + 1 %> of 6`, and line 14 renders `onboarding/step_#{@step}`). Issue #161 is that screen.

## Problem

The review heading says “Edit details for each item, then build your wardrobe.” (`app/views/onboarding/_step_3.html.erb` lines 1–2). Items already in the closet cannot be edited. Each one is a name, a category badge, an optional color badge, and a Remove button (`_step_3.html.erb` lines 9–20). Name, color, size, formality, and season are not fields, so a wrong color or a duplicate stays in when “Build My Wardrobe” generates the week.

Starter rows under that list are editable, but their name, color, and size inputs are named only by placeholders (`_step_3.html.erb` lines 40–45). Those placeholders are hidden once the field has a value, and the catalog name and color are prefilled, so the hint is already gone. The formality and season menus (`_step_3.html.erb` lines 46–55) have no label, no placeholder, and no accessible name that says which item they belong to. The custom-item template repeats the same unlabeled controls (`_step_3.html.erb` lines 64–89).

Every Remove control’s accessible name is the word “Remove”: the already-added `button_to` (`_step_3.html.erb` lines 18–19) and the custom-row button (`_step_3.html.erb` lines 87–88). A screen reader cannot tell which item a control belongs to.

## Root cause

Saved garments and the review form are separate, and nothing in the step 3 submit writes back to those rows.

- Already-added rows are rendered **outside** `form_with url: onboarding_path` (`_step_3.html.erb` lines 4–24, form starts at line 26). The only control is `button_to "Remove", garment_path(garment), method: :delete` (lines 18–19). `DELETE /garments/:id` is implemented (`GarmentsController#destroy`, `app/controllers/garments_controller.rb` lines 57–64) and removes the row in place because the wrapper id is `dom_id(garment)` (`_step_3.html.erb` line 10; `app/views/garments/destroy.turbo_stream.erb` line 1).
- `Onboarding::StepsController#handle_step_3` (`app/controllers/onboarding/steps_controller.rb` lines 65–91) permits `reviewed_items` and `custom_items` only (lines 69–75). `build_items` (lines 123–138) turns those into new starter/custom payloads. `Wardrobe::StarterImport` creates **new** garments (`app/services/wardrobe/starter_import.rb` lines 15–20). Rows already in `current_user.garments` are never assigned. The week is then generated from whatever is already stored (lines 86–91).
- Those saved rows come from closet-step intake (`GarmentsController#create`, `app/views/onboarding/_step_2.html.erb`), which is a different request from the review form. By step 3 they are persisted records, not unsaved starter hashes.
- `GarmentsController#edit` and `#update` (`app/controllers/garments_controller.rb` lines 49–55) both call `render_coming_soon(title: "Edit garment")` (`app/controllers/concerns/coming_soon.rb` lines 6–7). A PATCH to `garment_path` returns the coming-soon page and does not change the row (`spec/requests/garments_spec.rb` lines 263–279). That unfinished page is issue #125. Linking “Edit” at `edit_garment_path` does not correct anything.

`shared/nested_rows_controller.js` lines 9–11 rewrite `__IDX__` only on `[name]`. A label’s `for`, `id`, or `aria-label` in the custom template would stay duplicated across added rows.

## Proposed fix

Correct saved garments on the review submit itself. Do not send the user to `GarmentsController#edit` or `#update`, and do not implement issue #125 as part of this change.

### Where the write happens

`PATCH /onboarding` while `onboarding_step` is 3 already runs `handle_step_3` **before** `Planner::WeekPlanner.generate!`. Extend that action with a private method that updates owned garments and returns before import or week generation if any edit is invalid.

Param shape, keyed by garment id so it cannot collide with `reviewed_items`:

```text
existing_garments[<uuid>][name]
existing_garments[<uuid>][color]
existing_garments[<uuid>][size]
existing_garments[<uuid>][formality]
existing_garments[<uuid>][seasonality]
```

For each entry:

1. Load with `current_user.garments.find(id)`, the same ownership scope as `GarmentsController#set_garment` (`garments_controller.rb` lines 98–100). An id the user does not own raises `ActiveRecord::RecordNotFound` (404). Find every id before saving any row.
2. Permit only those five keys. Do not permit `category`, `source`, `image_status`, `brand`, `hidden_from_recommendations`, or other columns.
3. Assign `name`, `size`, `formality`, and `seasonality` straight onto the record. Assign `color` to `color_primary`, the same alias `Wardrobe::AddGarments` uses (`app/services/wardrobe/add_garments.rb` lines 47–49). Existing normalizations apply: name is squished, color is stripped and downcased, blank size/formality/seasonality become nil (`app/models/garment.rb` lines 26–30, 32–39).
4. If any assigned garment is invalid, re-render step 3 with those in-memory records (so the typed values and errors stay on screen), and do not call `StarterImport` or `WeekPlanner`. Save none of the batch.
5. If all are valid, `save!` them in one transaction, then run today’s starter import and week generation. The week must be built from the corrected attributes. Omit `existing_garments` entirely to leave saved rows unchanged, so a submit that only adds starter or custom items keeps today’s behavior.
6. An id missing from the payload is left as-is. Omission is not a delete. Remove stays `DELETE /garments/:id`.

Category stays the badge. This step corrects the five fields the issue names.

Blank formality or seasonality on a saved garment must not be coerced to the first `<option>` (`casual` / `all_season`). When the stored value is blank, render a selected blank option so an untouched submit keeps nil. Starter rows already fall back to the catalog when a reviewed field is blank (`build_items` uses `compact_blank`, `steps_controller.rb` lines 127–129). Do not reuse that fallback for saved garments; a blank submitted color or size clears the stored value.

### How the fields are marked up

Keep the already-added block **outside** the `form_with`. `button_to` emits its own `<form>`, and nesting that inside the review form is invalid HTML. Give the review form an explicit id (`html: { id: "wardrobe-review" }`). Point each edit control at it with the HTML `form="wardrobe-review"` attribute so “Build My Wardrobe” submits them. Keep `id="<%= dom_id(garment) %>"` on the row so `turbo_stream.remove @garment` still drops that row, and its unsaved inputs, without reloading the page or wiping edits on the other rows.

Prefill from the record: `name`, `color_primary`, `size`, `formality`, `seasonality`. Use the same option lists already in the starter row.

Accessible names include the item, using the name at render time (the saved name, or the catalog name for a starter row):

- sr-only `<label for="...">` on name, color, and size: “Name for White T-shirt”, “Color for White T-shirt”, “Size for White T-shirt”. Placeholders may stay as hints. They must not be the only name. Keep `placeholder="Item name"` on the custom template; `features/step_definitions/onboarding_steps.rb` lines 47–52 finds that input by placeholder.
- Visible text “Formality” and “Season” on those menus, plus an sr-only “ for White T-shirt” in the same `<label>`, in the already-added rows, the starter rows, and the custom template.
- Remove: visible text stays “Remove”. Set `aria-label` to “Remove #{garment.name}” on the `button_to`, and “Remove custom item N” on the template button.

Apply that label markup in all three places. A shared partial is fine if the custom template still emits the literal token `__IDX__` in `name`, `id`, `for`, and `aria-label`.

### Custom-row indexes

In `app/javascript/controllers/shared/nested_rows_controller.js` `add()`, replace `__IDX__` on `name`, `id`, `for`, and `aria-label` (today only `name` is rewritten, lines 9–11). Use a 1-based index in the accessible name (“Color for custom item 1”, “Remove custom item 1”) so two new rows are distinct before a name is typed. `remove()` can stay a DOM removal; that button is not a garment delete.

## Files

- `app/views/onboarding/_step_3.html.erb` — editable already-added fields associated with the review form; labels on starter, custom, and saved rows; distinct Remove names. Keep the row’s `dom_id` and the delete `button_to` outside the review form.
- `app/controllers/onboarding/steps_controller.rb` — permit and apply `existing_garments` inside `handle_step_3`, before `StarterImport` and `WeekPlanner`.
- `app/javascript/controllers/shared/nested_rows_controller.js` — substitute `__IDX__` on `id`, `for`, and `aria-label` as well as `name`.
- `spec/requests/onboarding/steps_spec.rb` — coverage below.

Do not change `GarmentsController#edit` or `#update`, routes, or the garment model.

## Tests

Add request examples in `spec/requests/onboarding/steps_spec.rb`. The view check belongs on `GET /onboarding` with `onboarding_step` 3, a saved garment, and one id in `session` isn’t available from a request spec’s session unless the example walks step 2 first (as the existing example at lines 37–54 does) or sets the session the way that example does.

- GET the review step with a saved garment whose name is “Sunglasses” and a selected starter such as “White T-shirt”. Expect labels “Color for Sunglasses” and “Color for White T-shirt”, visible “Formality” and “Season”, `aria-label="Remove Sunglasses"`, and inputs whose `form` is `wardrobe-review` with the saved name, color, size, formality, and season selected. Expect the category badge to remain text, not a select, on the saved row.
- PATCH `existing_garments[<id>]` with a new name, color `"Navy"`, size, formality, and seasonality. Expect redirect, `onboarding_step` 4, and the reloaded garment to store that name, `color_primary: "navy"`, and the submitted size, formality, and seasonality. Assert the request was `PATCH onboarding_path`, not `garment_path`.
- PATCH a blank name together with a valid `reviewed_items` row. Expect HTTP 200, step unchanged at 3, the saved name unchanged, and no new garment created from the starter row.
- PATCH `formality: "black_tie"`. Expect the review step re-rendered and the stored formality unchanged.
- PATCH another user’s garment id. Expect 404 and no change to that garment or to `onboarding_step`.
- PATCH with no `existing_garments` key, as in the current example at lines 98–120, still advances when a garment already exists and starter/custom params are empty.

Leave `spec/requests/garments_spec.rb` lines 263–279 as they are: edit and update still render “Coming soon” and persist nothing.

Cucumber that must keep passing without new steps: `features/onboarding/onboarding.feature` “Complete onboarding with the starter catalog”, “Building an empty wardrobe shows a validation message”, and “A custom item can be added in step 3”. The custom-item step depends on `placeholder="Item name"`.

## Risks

- Putting `button_to` inside `form_with` nests forms. The delete would submit the review fields, and the review form’s `_method=patch` would ride along. Keep Remove as its own form, outside the review form, with inputs opted in via `form="wardrobe-review"`.
- Saving edits after `WeekPlanner.generate!`, or rendering step 3 from the database after a failed assign, would plan the week from the old color or drop the user’s typed values. Validate and save first; on failure render the assigned objects.
- A `<select>` with no blank option submits its first option. Saved garments with nil formality or seasonality would become `casual` / `all_season` on an untouched “Build My Wardrobe”. Keep a selected blank option when the stored value is blank.
- `color_primary` is normalized to lowercase. Assertions and the color badge must expect `navy`, not `Navy`.
- Remove still deletes immediately through the existing Turbo stream. Edits on that row are discarded with the element; edits on other rows stay in the DOM only while the inputs live outside the removed id. The “Already added (N)” heading is not a target in `destroy.turbo_stream.erb` (that template updates `onboarding_garments_count`, which is the step 2 counter). The heading count can sit stale until the next full render. Do not retarget the shared destroy template for this.
- Changing color or name does not re-queue `Wardrobe::GenerateGarmentImageJob`. A product image already queued from the closet step can still show the previous color. Re-generating images is a separate cost and is not part of this fix.
- Labels use the name from render time. Editing the name field does not rewrite the other labels. The original name still identifies the row.

## Out of scope

- Issue #125: wardrobe-card edit, `GarmentsController#edit` / `#update`, and the coming-soon page. Review must not link there and must not depend on it.
- Editing category, brand, fit notes, photos, hide-from-outfits, or laundry from this step.
- Re-queuing product images after a color or name correction.
- Changing Remove into a deferred “delete on Build My Wardrobe” action, or changing `GarmentsController#destroy`.
- Step 2 closet cards (`app/views/onboarding/_step_2.html.erb`), which stay add-and-preview.
- Reworking `build_items` / `StarterImport` duplicate-on-retry behavior if week generation raises after a successful import. That path already commits new starter rows before `advance_to(4)`.
