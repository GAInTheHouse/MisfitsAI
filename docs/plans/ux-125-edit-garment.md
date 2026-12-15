# UX-125: Edit a wardrobe garment

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/125

## Problem

Wardrobe cards offer Hide from outfits, Delete, and To Laundry, and no Edit. A wrong name, category, or fit notes (the field the add form calls notes) can only be fixed by hiding the item or deleting it.

`GET /garments/:id/edit` returns 200 with the words "Edit garment" and "Coming soon" and nothing else. There is no header, no Wardrobe nav, no back link, no form, and no stylesheet. The same stub answers `PATCH /garments/:id` and does not save. Reported at 1280px and 768px. Delete sits beside Hide as the same ghost pill, so the destructive action has equal weight.

## Root cause

Editing was left as a placeholder, and the placeholder is rendered as a partial, which skips the application layout.

- `app/views/garments/_garment.html.erb` (lines 35–44) renders Hide, Retry image (only when `image_status` is `failed`), and Delete. There is no `edit_garment_path` link. Laundry actions live in `app/views/garments/_laundry_controls.html.erb` and are separate.
- `app/controllers/garments_controller.rb` (`edit` and `update`, lines 49–55) both call `render_coming_soon(title: "Edit garment")`. `set_garment` (line 98) already loads `current_user.garments.find`, so the route is authorized; it is just unimplemented. `PATCH` never calls `update` on the record.
- `app/controllers/concerns/coming_soon.rb` (`render_coming_soon`) does `render partial: "shared/empty_state"`. In Rails 8, `AbstractController::Layouts#_include_layout?` skips the layout when the render options include `:partial` and no explicit `:layout`. The response is only `app/views/shared/_empty_state.html.erb`: an `<h1>` and a `<p>`, with no doctype and no `stylesheet_link_tag`. CSS variables such as `--panel` never load, so the page is default type on white. `app/views/layouts/application.html.erb` (header, nav, mobile tab bar, flash) is not in the response. `current_nav` in `app/controllers/application_controller.rb` already treats `/garments` as the wardrobe section, but that only matters once the layout renders.
- `app/views/garments/_form.html.erb` is the add form and cannot be dropped onto edit as-is. It hardcodes `url: garments_path` (always `POST /garments`), the submit label "Add to wardrobe", and a "Generate a product image" checkbox that defaults to checked. `GarmentsController::MANUAL_FIELDS` is the right field list (name, category, color, formality, seasonality, brand, size, fit_notes). `manual_garment_attributes` (lines 108–112) also forces `source: "manual"` and `image_status: "placeholder"`, which is correct for create and wrong for an existing photo, search, or receipt item.
- `app/assets/tailwind/application.css` defines `.btn-primary` and `.btn-ghost` only. Hide and Delete in the card both use `btn-ghost px-3 py-1 text-xs`.
- `spec/requests/garments_spec.rb` ("edit and update", lines 263–279) locks the stub: the body must include "Edit garment" and "Coming soon", and a rename must leave the name unchanged.

`app/views/shared/_empty_state.html.erb` itself is fine. The wardrobe empty closet uses it from inside a real template (`app/views/garments/_empty.html.erb`), so that page keeps the layout. Only the controller `render partial:` path is bare.

## Proposed change

Ship the edit form. Do not leave the Coming soon URL in place.

1. On the card, add `link_to "Edit", edit_garment_path(garment)` in the action row, using the same `btn-ghost px-3 py-1 text-xs` as Hide, before Delete. Keep Hide, Retry image, the confirm string "Remove this item from your wardrobe?", and the laundry row unchanged.
2. Give Delete a secondary destructive style so it is not the same weight as Hide. Add a `.btn-danger` next to `.btn-ghost` (same pill shape, `color: var(--error)`, border mixed from `--error` and `--line`). Use it only on that Delete button. Do not restyle To Laundry or Mark Washed.
3. Add `app/views/garments/edit.html.erb` by copying `app/views/garments/new.html.erb`: heading "Edit garment", the form inside `shared/card`, and "Back to wardrobe". Rendering a template (not a partial) includes `layouts/application.html.erb`, so 1280px gets the header and 768px gets the bottom nav. Wardrobe stays the active nav item because `/garments` is already mapped.
4. Teach `app/views/garments/_form.html.erb` to serve both actions without changing add behavior:
   - Drop the hardcoded `url: garments_path`. `form_with model: garment` posts a new record to `POST /garments` and patches a saved record to `PATCH /garments/:id`. The add panel still passes `Garment.new`, so create is unchanged.
   - Submit "Add to wardrobe" when `garment.new_record?`, and "Save changes" when persisted.
   - Render "Generate a product image" only for a new record. Edit must not enqueue `Wardrobe::GenerateGarmentImageJob` or change `image_status`. The checkbox is not one of the item fields the issue asks to reuse.
   - Keep the wrapper id `manual_garment_form`. Create's Turbo Stream responses replace that id.
5. Implement `update` with a permit list of `MANUAL_FIELDS` only. Do not call `manual_garment_attributes`. Do not write `source`, `image_status`, `user_id`, price, hidden, laundry, or wear columns. Blank formality and seasonality can still fall back to `MANUAL_DEFAULTS`, matching create; the selects normally submit a value. Ignore `generate_image` if it is posted.
6. Responses, matching `create`:
   - Success, HTML and Turbo Stream: `redirect_to wardrobe_path` with notice "Updated #{name}." Turbo follows the redirect, so the card shows the new name and category.
   - Invalid HTML: `render :edit, status: :unprocessable_entity` with the existing error list.
   - Invalid Turbo Stream: `turbo_stream.replace("manual_garment_form", ...)` at 422, same as create. The edit form is a Turbo form (`form_with` defaults to Turbo), and the browser Accept header includes `text/vnd.turbo-stream.html`. A `render :edit` with no `respond_to` can 406.
7. Remove `include ComingSoon` from `GarmentsController`. Nothing else calls `render_coming_soon`. Delete `app/controllers/concerns/coming_soon.rb` so the next stub cannot repeat the bare-page bug. Leave `shared/_empty_state.html.erb`; the empty closet still renders it from a template.
8. Replace the coming-soon examples in `spec/requests/garments_spec.rb`. Do not change the phase 2 authorization sweep: another user's `GET` edit and `PATCH` update must stay 404 via `set_garment`, and a hijacked name must not persist.

Out of scope: image replace, price, source URL, sub-category, and rewriting outfit slots when category changes. An item already placed as `top` stays in that slot until the next week is generated.

## Files to touch

- `app/views/garments/_garment.html.erb` — Edit link; Delete uses `btn-danger`.
- `app/assets/tailwind/application.css` — `.btn-danger`.
- `app/views/garments/edit.html.erb` — new page, same structure as `new.html.erb`.
- `app/views/garments/_form.html.erb` — record-aware URL, submit label, and image checkbox.
- `app/controllers/garments_controller.rb` — real `edit` / `update`; drop `include ComingSoon`.
- `app/controllers/concerns/coming_soon.rb` — delete. No other references.
- `spec/requests/garments_spec.rb` — edit page, successful update, validation, and "source and image_status stay put".

No route change. `config/routes.rb` already has `resources :garments, only: [ :new, :create, :edit, :update, :destroy ]`. No migration.

## Risks

- Reusing the form with `url: garments_path` left in place would create a second garment instead of updating. The URL has to come from the record.
- Calling `manual_garment_attributes` from `update` would mark a photo or search item `source: "manual"` and `image_status: "placeholder"`.
- Leaving the image checkbox on edit, where it defaults to checked, would queue `GenerateGarmentImageJob` on every save. Omit it and ignore the param.
- Create's Turbo Stream still replaces `manual_garment_form`. Keep that id, and keep a new `Garment` on the add panel so "Add to wardrobe" and the image checkbox stay on the wardrobe page.
- `spec/requests/garments_spec.rb` will fail until the coming-soon expectations are replaced. `spec/requests/phase2_security_spec.rb` and `spec/requests/authorization_spec.rb` should keep passing as long as `set_garment` stays `current_user.garments.find`.
- Cucumber `features/wardrobe/manage.feature` clicks "Delete" and confirms "Remove this item from your wardrobe?". Keep both strings. An Edit link does not steal `click_button`.
- Changing category does not move the garment between outfit slots (`top_id`, `bottom_id`, and the rest). Say so only by not clearing those foreign keys. The next generate reads the new category.
- `fit_notes` is the notes field. There is no `notes` column.
- A long action row already wraps (`flex flex-wrap`). Edit adds one pill. Do not switch the row to a menu.

## Test plan

- Request: `GET /garments/:id/edit` is 200, includes "Edit garment", the garment name, "Save changes", "Back to wardrobe", and the layout marker "misfit". It does not include "Coming soon". It does not include "Generate a product image" or "Add to wardrobe".
- Request: `PATCH` name, category, and fit notes. The record changes, `source` and `image_status` stay as they were (use a non-manual source), no `GenerateGarmentImageJob` is enqueued, and the response redirects to the wardrobe with "Updated …".
- Request: blank name returns 422 and "Name can't be blank", and the name is unchanged. Repeat with `Accept: text/vnd.turbo-stream.html` and expect a replace of `manual_garment_form`.
- Request: posted `source`, `image_status`, and `user_id` are ignored.
- Request: another user's edit and update stay 404 (existing authorization examples).
- Request: `GET /wardrobe` includes an Edit link to `edit_garment_path` for a card, Hide still uses `btn-ghost`, and Delete uses `btn-danger` with the same confirm text.
- Request: `POST /garments` still creates a manual placeholder, still queues an image only when `generate_image=1`, and the Turbo Stream success and error examples still match `manual_garment_form`.
- Cucumber: the manage-wardrobe delete scenario still confirms "Remove this item from your wardrobe?" and removes the card.
- Manual at 1280px and 768px: from Pink Shorts (or any card), Edit opens inside the app chrome, Save changes returns to the wardrobe with the new name and category, and Delete is visually secondary to Hide.
