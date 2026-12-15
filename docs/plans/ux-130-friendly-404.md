# UX 130 — Friendly 404

GitHub issue: [GAInTheHouse/MisfitsAI#130](https://github.com/GAInTheHouse/MisfitsAI/issues/130)

Do not change 422 or 500 copy in this fix. Those pages stay on the static files. This plan only replaces the HTML 404 that a person can land on.

## Problem

An unknown URL on the Heroku demo (`/this-page-does-not-exist`, signed in or not) is the default Rails 404: white page, gray "404" watermark, red "Not Found", and no misfitAI header or nav.

`public/404.html` says: "The page you were looking for doesn’t exist. You may have mistyped the address or the page may have moved. If you’re the application owner check the logs for more information." There is no link. The log sentence is aimed at the developer, so a bad link strands the visitor.

Expected: a short sentence inside the misfitAI layout (`app/views/layouts/application.html.erb`), plus a way back. Signed-in people go to Wardrobe. Signed-out people go home.

## Root cause

Rails 8.1.4.1 (`config.load_defaults 8.0`). `config.exceptions_app` is unset, so the middleware stack uses `ActionDispatch::PublicExceptions` (`railties` `show_exceptions_app`). That app reads the numeric status from `PATH_INFO` and, for HTML, returns the matching file under `public/`.

Two different code paths serve that same 404 file.

1. **Unknown route (the reported bug).** `config/routes.rb` has no catch-all. `ActionDispatch::DebugExceptions` raises `ActionController::RoutingError`. `ActionDispatch::ExceptionWrapper.rescue_responses` maps that to `:not_found` (404). In production, `config/environments/production.rb` sets `config.consider_all_requests_local = false`, and `config.action_dispatch.show_exceptions` stays at the railtie default `:all` (`actionpack` railtie). Detailed exceptions are off, so `DebugExceptions` re-raises and `ActionDispatch::ShowExceptions` rewrites `PATH_INFO` to `/404` and calls `PublicExceptions`, which renders `public/404.html`. This happens before any controller, so `authenticate_user!` never runs. Signed-in and signed-out visitors see the same static page. `ShowExceptions` sits outside the session and CSP middleware; the original request has already loaded the session and Warden into `env` before the router raises.

2. **Missing record.** `app/controllers/application_controller.rb` `rescue_from ActiveRecord::RecordNotFound` calls `handle_not_found`, which does `render file: Rails.root.join("public/404.html"), status: :not_found, layout: false`. That bypasses the exceptions app and the layout in every environment, including development. Scoped finds such as `current_user.garments.find` in `app/controllers/garments_controller.rb` hit this path. JSON and other formats already `head :not_found`.

Development does not show `public/404.html` for an unknown URL. `config/environments/development.rb` sets `consider_all_requests_local = true`, so `DebugExceptions` renders the framework routing page instead. The demo matches production.

### How 422 and 500 are routed

Same production stack. `ShowExceptions` sets `PATH_INFO` to `/<status>` and `PublicExceptions` serves the static file when the request wants HTML.

| Status | When | File |
| --- | --- | --- |
| 422 | `ActionController::InvalidAuthenticityToken` and `InvalidCrossOriginRequest` map to `ActionDispatch::Constants::UNPROCESSABLE_CONTENT`. This app uses Rack 3.2.9, so that symbol is `:unprocessable_content` and the integer is still 422. `ActiveRecord::RecordInvalid` and `RecordNotSaved` are registered to the same symbol in `activerecord` railtie. | `public/422.html` |
| 500 | Anything else that is not rescued (`rescue_responses` defaults to `:internal_server_error`). | `public/500.html` |

`public/422.html` and `public/500.html` use the same static chrome and the same "application owner check the logs" sentence. Neither has a home link.

`ApplicationError` does not use those files. `handle_application_error` redirects HTML back (fallback `root_path`) and returns 422 JSON.

Test (`config/environments/test.rb`) sets `consider_all_requests_local = true` and `show_exceptions = :rescuable`. Request specs that raise a rescuable exception therefore get the detailed exception page, not `public/422.html`. `spec/requests/phase2_security_spec.rb` only asserts the 422 status for a bubbled `RecordInvalid`.

These responses are not the HTML error page and should stay as they are:

- `config/routes.rb` answers `/rails/active_storage/direct_uploads` with a plain-text 404 rack body.
- Feature gates and a few actions (`wardrobe/photo_intakes_controller.rb`, `wardrobe/photo_libraries_controller.rb`, `wardrobe/receipts_controller.rb`, `outfit_previews_controller.rb`) use `head :not_found` (empty body).

If the exceptions app itself raises, `ShowExceptions` returns a plain-text 500 failsafe ("If you are the administrator of this website…"). It does not fall through to `public/500.html`.

## Proposed change

Serve HTML 404s from a normal template in the application layout. Leave 422 and 500 on `PublicExceptions`.

Add a small Rack app, wired with `config.exceptions_app` in `config/application.rb` (or an initializer). For an HTML 404 only, invoke an `ErrorsController#not_found` action with the existing env. For every other status and format, delegate to `ActionDispatch::PublicExceptions.new(Rails.public_path)` so `public/422.html` and `public/500.html` are unchanged. Rescue any failure inside that wrapper and delegate to `PublicExceptions` as well, so a broken template cannot replace a 404 with the plain-text administrator failsafe.

`ErrorsController` subclasses `ApplicationController` and skips `authenticate_user!` and `require_onboarding!`. Render `app/views/errors/not_found.html.erb` with the default layout and status 404. Do not route `/404` back through the router; calling the action directly avoids a `RoutingError` loop. Calling `self.routes` would require extra `/404`, `/422`, and `/500` routes and is unnecessary if non-404 statuses stay on `PublicExceptions`.

Page copy: one plain sentence that the page is not here. No log instructions.

Link:

- Signed in: "Wardrobe" to `wardrobe_path`. `require_onboarding!` still runs on Wardrobe, so someone who has not finished setup is sent to onboarding instead of an empty wardrobe. That is the existing post-sign-in behavior (`after_sign_in_path_for`).
- Signed out: "Home" to `root_path` (`HomeController#show`, which already skips authentication).

`user_signed_in?` must read the Warden proxy already stored on the original request env. The signed-out branch of `app/views/layouts/application.html.erb` is the centered wordmark. The signed-in branch is the existing header and nav. `current_nav` for `/404` is nil, so no tab is highlighted.

Point `handle_not_found` HTML at the same template and layout, with status `:not_found`. Keep JSON and other formats as `head :not_found`.

Keep `public/404.html` on disk as the `PublicExceptions` fallback, but add a single `<a href="/">Home</a>` and drop the application-owner sentence. `/` is safe for both audiences because `HomeController#show` redirects a signed-in user through `after_sign_in_path_for`. That file is only seen when the friendly renderer fails.

Out of scope: rewriting `public/422.html` and `public/500.html`, the direct-upload plain-text 404, and `head :not_found` feature gates.

## Files to touch

- `config/application.rb` — set `config.exceptions_app` to the wrapper (or add `config/initializers/exceptions_app.rb` and leave `application.rb` alone).
- `app/controllers/errors_controller.rb` — new. Skip auth and onboarding. HTML 404 only.
- `app/views/errors/not_found.html.erb` — new. One sentence and the Wardrobe or Home link.
- `app/controllers/application_controller.rb` — `handle_not_found` renders that template instead of `public/404.html`.
- `public/404.html` — fallback only: remove the owner/logs sentence and add a link to `/`.
- `spec/requests/errors_spec.rb` — new request coverage described below.

Do not edit `public/422.html`, `public/500.html`, `config/routes.rb` (unless a route is truly required; the wrapper above does not need one), or the `head :not_found` controllers.

## Risks

- `ShowExceptions` does not re-run session, Warden, or CSP middleware. The friendly action depends on `env["warden"]` and `rack.session` already being set. Confirm `user_signed_in?` for a signed-in unknown URL. If it is always false, the page would offer Home to everyone; Home still redirects signed-in users, but the label would be wrong.
- `config/initializers/content_security_policy.rb` builds the script nonce from `request.session.id`. The layout also calls `csp_meta_tag`, `javascript_importmap_tags`, and `user_signed_in?`. A missing session should be rescued by the wrapper and fall back to `public/404.html`, not the plain-text failsafe.
- Rendering the full layout on a 500 would be unsafe if the failure is in the layout, the DB, or the session. This plan does not do that. 422 and 500 stay static.
- Taking over every status in `exceptions_app` without delegating would turn 422 and 500 into an empty `X-Cascade: pass` body. The wrapper must delegate those statuses.
- `allow_browser versions: :modern` is inherited. An old browser gets the existing browser block instead of this 404, same as the rest of the HTML app.
- Cross-user misses (`current_user.garments.find`) will show the signed-in shell and a Wardrobe link. Status stays 404. Do not reveal whether the id exists. Existing authorization specs only assert the status.
- Development will still show the framework routing page for unknown URLs until `consider_all_requests_local` is false. Missing-record 404s will show the new template immediately, because `rescue_from` does not consult that flag.

## Test plan

Add `spec/requests/errors_spec.rb`. In those examples only, set `Rails.application.env_config["action_dispatch.show_detailed_exceptions"]` to `false` and restore it afterward. With the test env's `consider_all_requests_local = true`, leaving it on makes `DebugExceptions` swallow `RoutingError` and the spec never reaches `exceptions_app`.

- Signed out, `GET /this-page-does-not-exist`: 404, body includes the misfitAI wordmark and a link to `/`, and does not include "application owner".
- Signed in (onboarded), same path: 404, body includes the Wardrobe nav link (`wardrobe_path`) and does not include "application owner".
- Signed in, `GET` another user's garment edit: still 404, same friendly copy, no other user's data.
- `GET /this-page-does-not-exist` with `Accept: application/json`: 404 and a non-HTML body (the `PublicExceptions` JSON), not the layout.
- A request that still maps to 422 (CSRF, with forgery protection on) or a forced unhandled 500 in production mode: body still contains the static `public/422.html` or `public/500.html` sentence. Do not assert that in the default test env without turning detailed exceptions off; a single example is enough to lock the delegation.
- Re-run `spec/requests/authorization_spec.rb` and the other request specs that expect `:not_found`. They should stay green because they check status, not the static sentence.

Manual, production-like (`consider_all_requests_local = false`): open `/this-page-does-not-exist` signed out and signed in at 1280px. Confirm the layout, the one sentence, and the correct link. Confirm `/privacy` and a real Wardrobe page still render. Then click the 404 link and land on Home or Wardrobe.
