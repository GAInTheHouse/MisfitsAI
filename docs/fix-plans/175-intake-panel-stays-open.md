# 175 — The add-items panel closes after a photo or receipt is saved

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/175

Fix plan only. No application code in this change.

## Problem

On the closet step, “Add selected” on a photo review or a receipt review sends the user back to that step with the add panel collapsed to “+ Add your own items … Expand”. The new garments are already listed under “Added to your wardrobe”. The next photo or receipt starts with another hunt for Expand.

The closet step is stored as `onboarding_step == 2`. `app/views/onboarding/show.html.erb` line 12 prints that as “Step <%= @step + 1 %> of 6”, which is the “Step 3 of 6” the issue describes. The partial is `app/views/onboarding/_step_2.html.erb`, rendered from `show.html.erb` line 14. `app/views/onboarding/_step_3.html.erb` is the later review step.

A manual add stays on the page. `GarmentsController#create` answers a Turbo Stream request (`app/controllers/garments_controller.rb` lines 30–32) with `app/views/garments/create.turbo_stream.erb`, so the `<details>` element is never replaced and stays open on Manual.

## Root cause

The panel is a `<details>` element that is open only when `params[:intake]` is present:

- `app/views/onboarding/_step_2.html.erb:26` — `<%= "open" if params[:intake].present? %>`

Nothing in the app sets that param. The only read is that line.

Photo and receipt “Add selected” are full-document posts, not streams. Both review forms set `data: { turbo_frame: "_top" }`:

- `app/views/wardrobe/photo_intakes/_review.html.erb:16` (submit button “Add selected” on line 25)
- `app/views/wardrobe/receipts/_review.html.erb:12` (submit button “Add selected” on line 34)

Both post to `Wardrobe::IntakeBatchesController#commit`. When the batch is ready and the user has not finished onboarding, the success redirect is `onboarding_path` with no query:

- `app/controllers/wardrobe/intake_batches_controller.rb:20` — `redirect_to (current_user.onboarding_complete? ? wardrobe_path : onboarding_path), notice: notice`
- `app/models/user.rb:33-35` — `onboarding_complete?` is `onboarding_completed_at.present?`

The follow-up `GET /onboarding` renders step 2 (the step index is unchanged by the commit). `params[:intake]` is absent, so the `<details>` has no `open` attribute.

Opening the panel is not enough to land on Photo or Receipt. `shared--tabs` does not read the query string.

- `app/javascript/controllers/shared/tabs_controller.js:6` — `index` is a number, default `0`.
- Lines 7–14 — `select` uses a Stimulus action param (`event.params.index`, from `data-shared--tabs-index-param` on a click) or the clicked tab’s position. There is no `URLSearchParams` or `location` read.
- Lines 23–34 — `indexValueChanged` calls `refresh()`, which shows the panel at `indexValue` and hides the others. That runs on connect.

The closet markup never sets `data-shared--tabs-index-value` (`_step_2.html.erb:32`). The default is Search:

- Line 34 — Search is `aria-selected="true"`.
- Line 52 — the Search panel is the only one without `hidden`.
- Line 57 — Manual is `hidden`.
- Line 62 — Photo is `hidden` (rendered only when `Feature.enabled?(:photo_intake)`, lines 40–43 and 61).
- Line 70 — Receipt is `hidden` (rendered only when `Feature.enabled?(:receipts)`, lines 45–48 and 69).

With both flags on (`config/features.yml` default, and the `test` env inherits them), the indexes are Search 0, Manual 1, Photo 2, Receipt 3. Turning `photo_intake` off drops Photo, and Receipt becomes 2. A numeric query value would point at the wrong tab whenever a flag is off. `data-shared--tabs-index-param` on `app/views/outfits/index.html.erb:78` is a click param, not a URL param, and the closet buttons do not set it.

The same `#commit` serves library batches (“photos you already have”). That form sits inside the Photo panel (`app/views/wardrobe/photo_intakes/_upload_form.html.erb:19-44`, rendered from `_step_2.html.erb:62-65`). `keeps_draft_image?` (`intake_batches_controller.rb:45-47`) is true for both `photo` and `library`. There is no Library tab.

## Proposed fix

Keep the onboarded redirect as `wardrobe_path` with no query. Existing photo and receipt specs expect that exact location.

When onboarding is incomplete, redirect to `onboarding_path(intake: tab)`:

- `receipt` when `@batch.receipt?`
- `photo` for a photo batch and for a library batch

Pass the tab name, not an index. Add a private method next to `show_path` and call it from line 20. Keep the `notice:` argument so “N items added” still renders from `app/views/layouts/application.html.erb:52`.

In `_step_2.html.erb`, build the tab list in the same order the buttons render: `search`, `manual`, then `photo` if that flag is on, then `receipt` if that flag is on. Let `params[:intake]` select a key only when it is in that list. Otherwise use `search`. The selected index is `tab_keys.index(selected_key)`.

Use that index in three places, the same way `app/views/garments/_add_panel.html.erb:11-21` does:

- `data-shared--tabs-index-value` on the `shared--tabs` element (line 32)
- `aria-selected` on each tab button (lines 34–48)
- `hidden` on every panel that is not selected (lines 52, 57, 62, 70)

`indexValueChanged` runs on connect and calls `refresh()`. The server `hidden` and `aria-selected` values have to match the index, or the first paint (and a browser without JS) shows Search and then Stimulus swaps it.

Leave the `<details>` rule as “open when `params[:intake]` is present” (line 26). `intake=photo` and `intake=receipt` are present, so the panel opens on the tab just used. A normal `GET /onboarding` has no param: the panel stays closed and the index stays 0. An unrecognized value such as `intake=library` still opens the panel and falls back to Search, which avoids a Stimulus index that hides every panel.

Do not teach `shared/tabs_controller.js` to read the URL. The closet step already has the param, and the index belongs in the HTML.

## Files

- `app/controllers/wardrobe/intake_batches_controller.rb` — line 20, plus a private return path. Photo and library both use `intake=photo`. Receipt uses `intake=receipt`. Onboarded users still go to `wardrobe_path`.
- `app/views/onboarding/_step_2.html.erb` — lines 26–75. Compute the tab list and index, and set the Stimulus value, `aria-selected`, and `hidden` from it. Line 26 stays a presence check.

Specs to extend are listed under Tests. Do not change `app/javascript/controllers/shared/tabs_controller.js`.

## Tests

`config/features.yml` sets `onboarding: false` in `test`. That only makes `require_onboarding!` return early (`app/controllers/application_controller.rb:37`). `#commit` still branches on `onboarding_completed_at`. Photo and receipt request specs use `create(:user, :onboarded)`, so their existing `redirect_to(wardrobe_path)` examples stay as they are. New examples need their own user with `onboarding_completed_at` nil and `onboarding_step: 2`. Do not replace the shared `let(:user)`.

`Onboarding::StepsController` skips `require_onboarding!` (`app/controllers/onboarding/steps_controller.rb:4`). `follow_redirect!` from a commit at step 2 renders `_step_2`. In test, `photo_intake` and `receipts` are on, so Photo is index 2 and Receipt is index 3.

Add these examples:

1. `spec/requests/wardrobe/photo_intakes_spec.rb`, inside the commit describe. Incomplete user, ready photo batch, “Add selected”. Expect `redirect_to(onboarding_path(intake: "photo"))` and the existing count notice. `follow_redirect!` and expect the closet body to include an open `<details`, `data-shared--tabs-index-value="2"`, the Photo button `aria-selected="true"`, the Photo panel without `hidden`, and the new garment name inside `#wardrobe_grid`. Search, Manual, and Receipt panels stay `hidden`.

2. `spec/requests/wardrobe/receipts_spec.rb`, same shape, expecting `onboarding_path(intake: "receipt")` and `data-shared--tabs-index-value="3"`, with the Receipt panel visible.

3. `spec/requests/wardrobe/photo_libraries_spec.rb`. The onboarded commit example (the “adds the detected clothes” example) does not assert a location. Expect `redirect_to(wardrobe_path)` there. Add an incomplete-user example that expects `onboarding_path(intake: "photo")`, because the library form lives on the Photo tab.

4. `spec/requests/onboarding/steps_spec.rb`, user at `onboarding_step: 2`:
   - `GET /onboarding` with no query: the closet `<details>` has no `open`, and the index value is `"0"` (Search visible, the other panels `hidden`).
   - `GET /onboarding?intake=photo` and `?intake=receipt`: panel open, indexes `"2"` and `"3"`, matching `aria-selected` and `hidden`.
   - `GET /onboarding?intake=library`: panel open, index `"0"` (Search). This locks the fallback so a library kind is never used as a tab name.
   - With `photo_intake` stubbed off, `GET /onboarding?intake=receipt` uses index `"2"` and the Photo button is absent. Stub the way `spec/requests/garments_spec.rb:82-84` does: `allow(Feature).to receive(:enabled?).and_call_original`, then override `:photo_intake`. `Feature.defaults` is memoized (`app/models/feature.rb:15`), so do not flip `config/features.yml` inside the example.

The onboarded photo and receipt commit examples must still expect `wardrobe_path` with no query string.

## Risks

`refresh()` on connect overwrites `hidden` and `aria-selected` from the Stimulus index. Setting the value and leaving today’s `hidden` flags (Search shown, Photo hidden) flashes Search, then swaps. Set all three from the same index.

An index past the rendered tabs hides every panel (`panel.hidden = i !== index` for each panel). That is why the URL carries `photo` or `receipt` and the view clamps to a rendered key.

`redirect_to onboarding_path(intake: …), notice: notice` must keep the notice keyword. A path-only redirect would drop “N items added”.

The commit redirect does not change `onboarding_step`. The param only affects `_step_2.html.erb`. A commit while the stored step is something else returns to that step, and the param is unused. The upload UI for this bug is on step 2, and starting a review does not advance the step.

## Out of scope

- Issue #157. `app/views/garments/create.turbo_stream.erb:2` prepends the card to `#garments`, which is the wardrobe list. The closet list is `#wardrobe_grid` (`_step_2.html.erb:17-19`). The same template updates `#onboarding_garments_count` twice (lines 8 and 10). Photo and receipt “Add selected” avoid that stream: they reload the closet step, which prints `current_user.garments.recent` into `#wardrobe_grid`. Leave the stream alone.
- Manual and Search HTML fallbacks. `GarmentsController#post_intake_path` (`garments_controller.rb:118-119`) and `Wardrobe::SearchesController#select` (`app/controllers/wardrobe/searches_controller.rb:36`) redirect incomplete users to `onboarding_path` with no `intake`. Turbo is what those forms use, and that path does not reload the page. `spec/requests/onboarding/steps_spec.rb:105` expects the non-Turbo manual post to redirect to plain `onboarding_path`.
- `Wardrobe::IntakeBatchesController#destroy` (lines 28–30), which goes to `new_wardrobe_photo_intake_path` or `new_wardrobe_receipt_path`.
- The not-ready redirect (line 11) and the invalid-edit render (lines 21–24). Both stay on the review.
- The wardrobe page after onboarding is complete. `app/views/garments/_add_panel.html.erb` does not read `params[:intake]`; it opens Describe item. Finished users keep `wardrobe_path`.
- Any change to `shared/tabs_controller.js`, or selecting Search/Manual from this redirect.
