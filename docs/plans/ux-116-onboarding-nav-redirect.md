# UX-116: Calendar, Outfits, Shop, and Laundry silently reopen onboarding

Issue: [#116](https://github.com/GAInTheHouse/MisfitsAI/issues/116)

Do not treat this as a product change. It is the fix plan only.

## Problem

Until `onboarding_completed_at` is set, four labeled destinations do not open. Each request 302s once to `/onboarding` with no flash. The address bar becomes `/onboarding`, and the page is whatever step the user is already on. In the reported case that is step 6 of 6, "Your first week of outfits." Nothing says Shop, Calendar, Outfits, or Laundry was blocked.

On that screen the desktop header underlines Profile. A second row under the header repeats Wardrobe, Calendar, Outfits, and Profile, with Profile checked. The user cannot tell where they are.

Wardrobe and Profile themselves stay reachable. The laundry control that fails is the "Laundry & Wear History" link on Wardrobe, which points at `/wear_history`.

## Root cause

### Silent redirect

`ApplicationController` runs `require_onboarding!` on every request (`app/controllers/application_controller.rb`, lines 7 and 36–52). When `Feature.enabled?(:onboarding)` is true and `current_user.onboarding_completed_at` is blank, the filter `redirect_to onboarding_path` and sets no notice or alert.

The filter returns early for an allowlist (`controller_path.in?` at lines 43–48, plus `onboarding/`, Devise, pages, admin, and API). That allowlist includes `garments` and `profiles`, so Wardrobe and Profile work. It does not include the four destinations:

| Label the user clicked | Path | Controller | Why it redirects |
| --- | --- | --- | --- |
| Shop | `GET /shop` | `ShopRecommendationsController` | not allowlisted |
| Calendar | `GET /week_plan` | `WeekPlansController` | not allowlisted |
| Outfits | `GET /outfits` | `OutfitsController` | not allowlisted |
| Laundry & Wear History | `GET /wear_history` | `WearHistoriesController` | not allowlisted. Link is `wear_history_path` in `app/views/garments/show.html.erb` |

The same filter also blocks sibling writes: `POST /shop/refresh` and shop click/purchase/dismiss, week-plan demo/generate, calendar sync, week events, outfit regenerate/wear, `GET /outfits/today` and `GET /weather`, `PATCH /garments/:id/laundry`, and `POST /wardrobe/wash_all`. Those must stay blocked. They must not be "fixed" by adding the controllers to the allowlist, because the real actions have side effects (`Shopping::RecommendationBuilder`, `Planner::WeekPlanner.ensure_week!` / `generate!`, laundry state changes, calendar sync jobs).

The redirect does not move `onboarding_step`. Step 6 of 6 is just how step index 5 is labeled: `app/views/onboarding/show.html.erb` prints `Step <%= @step + 1 %> of 6`, and `app/views/onboarding/_step_5.html.erb` is titled "Your first week of outfits." `Onboarding::StepsController#show` renders the user's current step.

Production and development turn the flag on (`config/features.yml` default `onboarding: true`). The test env default is `onboarding: false`, so request specs miss this unless they set `FEATURE_ONBOARDING=true`.

### Profile looks selected on `/onboarding`

`current_nav` (`app/controllers/application_controller.rb`, lines 14–24) returns `:profile` for any path starting with `/profile`, `/onboarding`, `/measurements`, `/avatar`, or `/face_references`.

`nav_link_class` and `mobile_tab_class` (`app/helpers/application_helper.rb`, lines 18–25) add `font-semibold underline` when `current_nav == key`. The header Profile link uses that helper (`app/views/layouts/application.html.erb`, line 36). After the redirect, the path is `/onboarding`, so Profile is underlined even though the user did not open Profile.

Shop never uses `nav_link_class` (layout line 33, hardcoded gray classes) and `current_nav` has no `:shop` branch, so Shop cannot look selected even when the path is `/shop`.

### Duplicate stepper

`show_setup_stepper?` is true for the whole incomplete-onboarding period (`app/helpers/application_helper.rb`, lines 4–6). The layout renders `shared/stepper` under the header (line 44). `app/views/shared/_stepper.html.erb` repeats Wardrobe, Calendar, Outfits, and Profile. Profile is passed `complete: true` always (line 11), so it shows a check. `stepper_step` also bolds the item whose key equals `current_nav`, so on `/onboarding` the stepper's Profile item is both checked and active.

The desktop header is `hidden md:flex` (layout line 31). At the reported 1280px width both rows are on screen. Cucumber's default window is the same size (`features/support/env.rb`, `window_size: [ 1280, 900 ]`). `features/navigation/stepper.feature` currently expects those check marks on desktop visits to `/wardrobe`.

## Proposed change

Keep the gate. Change what an incomplete user sees, and stop classifying `/onboarding` as Profile.

1. **Stay on the URL they asked for, and say why.** In `require_onboarding!`, for HTML GET and HEAD, render a small locked page instead of `redirect_to onboarding_path`. Rendering from the `before_action` must halt the chain so `ShopRecommendationsController#index`, `OutfitsController#index`, and `WeekPlansController#show` do not run. Use HTTP 200 so the address bar stays on `/shop`, `/week_plan`, `/outfits`, or `/wear_history`.

   Copy, with one continue link to `onboarding_path`:
   - When `onboarding_step >= 5`: "Finish your first week to open {Section}."
   - Otherwise: "Finish setup to open {Section}."

   `{Section}` is Shop, Calendar, Outfits, or Laundry from the path (`/shop`, `/week_plan` or `/calendar_sync`, `/outfits` or `/weather`, `/wear_history` or a laundry member route). Anything else still blocked can say "this page".

   For other verbs, do not perform the write and do not send the user to `/onboarding` with an empty flash. `redirect_back` to `wardrobe_path` with `alert:` set to the same sentence. Turbo form posts (laundry buttons, shop refresh) follow that redirect and show `shared/flash`.

   JSON and any other format: `403` with the same sentence, no redirect.

2. **Do not highlight Profile on `/onboarding`.** Remove `"/onboarding"` from the `:profile` branch of `current_nav`. Leave `/profile`, `/measurements`, `/avatar`, and `/face_references` mapped to `:profile`. With no match, `current_nav` is nil and no header item is underlined. Direct visits and the post-sign-in redirect (`after_sign_in_path_for`) still land on `/onboarding`; only the highlight changes. Do not change that sign-in destination.

   Because locked GET requests keep their path, the existing prefixes already select Calendar (`/week_plan`) and Outfits (`/outfits`). Add a `:shop` branch for paths starting with `/shop`, and point the header Shop link at `nav_link_class(:shop)` so a locked Shop page underlines Shop. Laundry has no header item; leave `/wear_history` unselected and let the locked heading say Laundry.

3. **Drop the second row where the header already lists those destinations.** Add `md:hidden` to the stepper wrapper in `app/views/shared/_stepper.html.erb`, so at `md` and up (including 1280px) the header is the only destination row. Keep the stepper below `md`, where the header links are `hidden` and the check marks are the progress cue. Do not change Profile's hardcoded `complete: true`; `features/navigation/stepper.feature` treats that check as intentional, and it will only be asserted on the mobile viewport after this change.

Do not add Shop, Calendar, Outfits, or Laundry controllers to the `require_onboarding!` allowlist. Do not change onboarding step content.

## Files to touch

- `app/controllers/application_controller.rb` — replace the bare redirect; drop `/onboarding` from `current_nav`; add `:shop`.
- `app/views/shared/onboarding_locked.html.erb` — new template: heading, the one sentence, link to `onboarding_path` labeled "Continue".
- `app/views/layouts/application.html.erb` — Shop link uses `nav_link_class(:shop)`. Fix the stray indent on that line while editing it.
- `app/views/shared/_stepper.html.erb` — `md:hidden` on the outer bar.
- `spec/requests/onboarding/nav_gate_spec.rb` — new request coverage. Test env leaves onboarding off, so wrap examples in `with_env("FEATURE_ONBOARDING" => "true")`.
- `features/navigation/stepper.feature` — move the three check-mark scenarios under `@mobile` so they run at 390px. Leave "Stepper is hidden after onboarding is complete" on the desktop window.

No change to `config/features.yml`, `Navigation`, or onboarding step templates.

## Risks

- A locked GET must not call `Shopping::RecommendationBuilder`, `Planner::WeekPlanner.ensure_week!`, or enqueue `Planner::SyncCalendarJob`. Assert the builder is not called and no week plan or job is created.
- Laundry `button_to` and shop refresh are non-GET and often Turbo. A `format.html` redirect with an alert matches `handle_application_error`. If the locked branch only `render`s HTML for every verb, a Turbo POST can paint a full layout over the wardrobe. Keep GET/HEAD on the locked template and other verbs on `redirect_back`.
- `redirect_back` needs `fallback_location: wardrobe_path` for requests with no referrer.
- Allowlisted flows (wardrobe, profile, photo intake, garments, face references) must keep working while onboarding is incomplete. The photo-library request spec already covers one of those.
- `nav_link_class` always includes `hover:underline`. An assertion that the Profile `href` "includes underline" passes for the inactive link too. Match the class token `underline` or the pair `font-semibold underline`.
- Hiding the stepper with `md:hidden` leaves the nodes in the DOM. Capybara's default visible filter ignores `display: none`, so the existing desktop stepper scenarios fail until they are tagged `@mobile`.
- Completed users (`onboarding_completed_at` present) and requests with the feature flag off must still hit the real actions. The early returns in `require_onboarding!` stay first.

## Test plan

- Request, `FEATURE_ONBOARDING=true`, user factory `:onboarded_step_5` (step 5, not completed):
  - `GET /shop`, `GET /week_plan`, `GET /outfits`, `GET /wear_history` are 200, not a redirect. Body contains "Finish your first week to open Shop/Calendar/Outfits/Laundry" and a link to `/onboarding`.
  - Those responses do not create purchase recommendations, week plans, or enqueued planner jobs.
  - Body for `/shop` marks the Shop header link selected. `/week_plan` selects Calendar. `/outfits` selects Outfits. None of them select Profile.
  - `GET /onboarding` does not select Profile, Wardrobe, Calendar, or Outfits. Body still says "Step 6 of 6" and "Your first week of outfits".
  - `GET /profile` still selects Profile. `GET /wardrobe` still returns the wardrobe, not the lock.
  - Same user with `onboarding_step` 2: the sentence is "Finish setup to open Calendar", not "first week".
  - `PATCH` laundry and `POST /shop/refresh` do not change garment or recommendation rows and do not 302 to `/onboarding`. They redirect back or to the wardrobe fallback with the alert set.
- Request, same flag, factory `:onboarded`: `GET /shop` and `GET /outfits` are the real pages, not the lock.
- Request, flag unset (test default): an incomplete user is not locked, matching today's test default.
- Cucumber: check-mark scenarios pass at the `@mobile` size. At 1280px, an incomplete user on `/onboarding` does not see a visible `[data-stepper-step]`. After onboarding, the stepper stays hidden at both sizes.
- Manual at 1280px, signed in with a wardrobe and onboarding still incomplete: header Shop, Calendar, Outfits, and the Wardrobe "Laundry & Wear History" link each stay on their own URL, show the one sentence and Continue, and do not underline Profile. Opening `/onboarding` directly underlines nothing. The second Wardrobe › Calendar › Outfits › Profile row is gone. Below `md`, that progress row can remain, and Profile is not bolded on `/onboarding`.
