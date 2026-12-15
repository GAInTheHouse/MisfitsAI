# Fix plan: onboarding add updates the count but hides the card (#157)

## Problem

On the closet step (shown as “Step 3 of 6”, rendered from `app/views/onboarding/_step_2.html.erb` when `@step` is 2), Manual add and Search → Add to wardrobe save the garment, show the flash (“Added … to your wardrobe.”), and increase “Added to your wardrobe (N)”. The new card does not appear until a full reload. A reload shows the item, so the write succeeded. People add the same piece again because the count and the cards disagree.

The reported demo (`test@test.com`) already had three cards, so the count went 3 → 4 (manual) and 4 → 5 (search) while the new card stayed missing.

## Root cause

Manual create and search-add share one Turbo Stream template. That template inserts the card into `#garments`, which exists on the wardrobe page and not on the closet step. The closet step lists the same partial inside `#wardrobe_grid`. Turbo skips a stream action whose target is missing, so the prepend is a no-op on this page while the flash and the count update still run.

`app/views/garments/create.turbo_stream.erb` lines 1–10:

- Line 2 prepends `garments/garment` to `garments`.
- Line 6 updates `#flash`. `#flash` is in `app/views/layouts/application.html.erb` (line 52), so the notice shows on onboarding.
- Lines 8 and 10 are the same action twice: `turbo_stream.update "onboarding_garments_count", current_user.garments.count.to_s`. The span exists on the closet step (`_step_2.html.erb` line 14), so the count changes. The second update is redundant.

`#garments` is only declared in `app/views/garments/_inventory.html.erb` line 12 (inside the wardrobe inventory frame). The closet step does not render that partial. Its list is `app/views/onboarding/_step_2.html.erb` lines 17–20: `#wardrobe_grid`, each item via `render "garments/garment"`. Newest first, because `Garment.recent` is `created_at: :desc` (`app/models/garment.rb` line 51).

Both entry points render this template:

- `GarmentsController#create` (`app/controllers/garments_controller.rb` lines 30–32) responds with `format.turbo_stream` and no explicit render, so Rails uses `garments/create.turbo_stream.erb`. HTML falls back to `post_intake_path` (line 118), which is `onboarding_path` until onboarding is complete.
- `Wardrobe::SearchesController#select` (`app/controllers/wardrobe/searches_controller.rb` lines 32–34) sets the same notice and `render "garments/create"`. HTML redirects to `onboarding_path` for the same reason (line 36).

There is a second gap on the same step for a closet that is still empty. `_step_2.html.erb` line 11 always renders `#onboarding_added_garments`, but adds the `hidden` class when `current_user.garments.none?`. `#wardrobe_grid` and the count span sit inside that hidden wrapper. A prepend into `#wardrobe_grid` would insert the first card into a hidden parent, so a brand-new closet would still show only the flash until reload. The reported session already had items, so the wrapper was visible and the missing card was only the wrong target. A fix that only retargets the prepend still leaves the first add hidden.

`turbo-rails` 2.0.23 has no stream action that removes a CSS class, so un-hiding has to be a replace of `#onboarding_added_garments` (or equivalent markup), not a class toggle.

## Proposed fix

Keep the wardrobe-page actions in `app/views/garments/create.turbo_stream.erb`. Add one replace that refreshes the closet panel, and delete both count updates.

1. Extract lines 11–23 of `app/views/onboarding/_step_2.html.erb` into `app/views/onboarding/_added_garments.html.erb` with local `garments`. Root element stays `id="onboarding_added_garments"`. Keep `class="w-full mb-6 <%= "hidden" if garments.none? %>"`. Keep the count span `id="onboarding_garments_count"` showing `garments.size`. Keep `id="wardrobe_grid"` and `render partial: "garments/garment", collection: garments` (the collection is already `recent`, so the new card is first). Do not call `current_user` inside `garments/_garment`; that partial is also rendered from broadcasts.

2. In `_step_2.html.erb`, replace the inlined block with `render "onboarding/added_garments", garments: current_user.garments.recent`.

3. In `create.turbo_stream.erb`:
   - Leave line 1 (`remove "wardrobe_empty"`), line 2 (`prepend "garments"`), the `wardrobe_status` replace, the `manual_garment_form` replace, and the flash update.
   - Delete lines 8 and 10 (both `onboarding_garments_count` updates).
   - Add `turbo_stream.replace "onboarding_added_garments", partial: "onboarding/added_garments", locals: { garments: current_user.garments.recent }`.

Do not also prepend to `wardrobe_grid`. Stream actions run in order against the live DOM. A replace that already contains the new card, followed by a prepend into `#wardrobe_grid`, would show the card twice. Do not change the `#garments` prepend into a `#wardrobe_grid` prepend: the wardrobe page has no `#wardrobe_grid`, and its live insert depends on `#garments`.

After a successful save the relation is non-empty, so the replaced panel has no `hidden` class. That covers the reported case (panel already visible, count moves, card was missing) and the empty-closet case (panel was hidden). The count in the replaced panel matches the cards, so the separate count updates are unnecessary. Missing targets are ignored, so the wardrobe page still only applies the `#garments` prepend, empty-state removal, status replace, form reset, and flash. The closet step ignores `#garments`, `#wardrobe_empty`, and `#wardrobe_status`, and applies the panel replace, form reset, and flash.

No controller change. Both actions already render this template.

## Files to change

- `app/views/garments/create.turbo_stream.erb` — replace `#onboarding_added_garments`; remove the two count updates; keep the `#garments` prepend.
- `app/views/onboarding/_step_2.html.erb` — render the extracted partial.
- `app/views/onboarding/_added_garments.html.erb` — new partial, shared by the step and the stream.

## Tests to add or update

- `spec/requests/garments_spec.rb`, example “responds with Turbo Streams that add the card and refresh the page parts” (around the `prepend` / `wardrobe_status` / `manual_garment_form` / `flash` assertion). Keep those assertions. Also expect `action="replace" target="onboarding_added_garments"`. Expect zero `action="update" target="onboarding_garments_count"` (the count now lives in the replaced partial).
- Add a request example in `spec/requests/garments_spec.rb` (or `spec/requests/onboarding/steps_spec.rb`) for a user with `onboarding_step: 2` who is not onboarded (`:new_user`). `POST /garments` with `Accept: text/vnd.turbo-stream.html`. With no prior garments, the body replaces `onboarding_added_garments`, includes the new name inside that panel, includes `id="wardrobe_grid"`, shows count `1`, and does not leave the panel `hidden`. With one existing garment, the body includes both names and the new name first (`recent` order).
- `spec/requests/wardrobe/searches_spec.rb`, example “prepends the card with a Turbo Stream response”. Keep `action="prepend" target="garments"`. Also expect `action="replace" target="onboarding_added_garments"` and a single copy of the result title inside the replaced panel (no second prepend). Add a sibling example with `onboarding_step: 2` so the closet step is the documented caller; the template is the same for an onboarded user.
- Leave `spec/requests/onboarding/steps_spec.rb` “allows adding a manual garment during onboarding and continuing past step 3 without starter catalog items” as the HTML redirect coverage. It posts without a Turbo Stream header, so it does not catch this bug.
- `features/wardrobe/manual_add.feature` stays the wardrobe-page regression (onboarded user, card lands in `#garments`). No new Cucumber scenario is required if the request specs assert the stream targets.

## Risks

- Dropping the `#garments` prepend, or pointing it only at `#wardrobe_grid`, restores the closet step and breaks live insert on the wardrobe page (`features/wardrobe/manual_add.feature`, `spec/requests/garments_spec.rb`).
- Prepending to `#wardrobe_grid` in addition to replacing `#onboarding_added_garments` duplicates the new card.
- Replacing the panel re-renders every closet card. `Wardrobe::GarmentBroadcasts.image_changed` later replaces by `dom_id`, and image jobs run after this response, so the usual order still updates the new card. A broadcast that landed before this replace would be overwritten until the next broadcast.
- The partial must keep root id `onboarding_added_garments`. A second add replaces that node again.
- `garments.size` must match the rendered collection. `recent` is an order, not a limit, so it stays equal to `current_user.garments.count`.

## Out of scope

- `app/views/garments/destroy.turbo_stream.erb`. Remove-by-dom-id already drops the card inside `#wardrobe_grid`, and its count update is a single line (line 8). Deleting the last onboarding garment does not put `hidden` back on the panel and does not insert an empty state into `#wardrobe_grid`.
- Photo and receipt intake. They do not render `garments/create`. Image and review updates go through broadcasts (`Wardrobe::GarmentBroadcasts`, intake batch jobs).
- Starter-catalog checkboxes on this step, and custom items on the next step (`_step_3.html.erb`).
- Wardrobe filters, `#wardrobe_status`, and `#wardrobe_empty` behavior.
