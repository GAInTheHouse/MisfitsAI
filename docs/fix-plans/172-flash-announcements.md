# Fix plan: sign-in and success flashes are not announced (#172)

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/172

Fix plan only. No application code in this change.

## Problem

A failed sign-in shows “Invalid email or password.” above the “Log in” heading. The email stays filled and the password is cleared, which is the right form state, and nothing moves focus to the message. “Signed in successfully.” and “Welcome to your wardrobe!” are the same kind of silent banner. Assistive technology has no alert or status to read, so the page sounds unchanged.

## Root cause

One partial paints every flash, and that partial is a plain div.

`app/views/shared/_flash.html.erb` lines 1–8 loop `flash.each` and wrap each value in a div (lines 4–6) with a border and a color. `alert` uses `var(--error)`; every other key uses `var(--ink)`. The div has no `role`, no `aria-live`, and no `tabindex`. The only mount is `app/views/layouts/application.html.erb` line 52:

```erb
<div id="flash"><%= render "shared/flash" %></div>
```

Mailer layouts do not render it. The HTML page mounts it only from the application layout. Turbo Stream updates render the same partial into that node and replace its contents: `app/controllers/application_controller.rb` lines 59–60, `app/controllers/profiles_controller.rb` line 36, `app/controllers/measurements_controller.rb` line 17, `app/controllers/wardrobe/searches_controller.rb` line 60, `app/views/garments/create.turbo_stream.erb` line 6, and `app/views/garments/destroy.turbo_stream.erb` line 6. The partial itself must not contain `#flash`; `spec/controllers/application_controller_spec.rb` lines 23–26 lock that in, because `replace` would delete the container.

### “Invalid email or password.”

That sentence is not in a view. Both Devise failure strings interpolate to it:

- `config/locales/devise.en.yml` line 12 — `devise.failure.invalid`: `"Invalid %{authentication_keys} or password."`
- line 15 — `devise.failure.not_found_in_database`: the same sentence

`config.authentication_keys` is left commented (`config/initializers/devise.rb` line 49), so the key is the Devise default `:email`. The human name is lowercased inside the sentence, which produces “Invalid email or password.”

Devise 5.0.4 (`Gemfile.lock`) chooses the key in the database strategy:

- A real email and a wrong password fails in `validate` with `resource.unauthenticated_message` (`lib/devise/strategies/authenticatable.rb` lines 37–44). The model default is `:invalid`.
- An unknown email fails with `:not_found_in_database` (`lib/devise/strategies/database_authenticatable.rb` lines 23–24). `config.paranoid` is unset, so this is the branch that runs.

There is no local sessions controller. `config/routes.rb` lines 7–8 override only `omniauth_callbacks` and `registrations`. `Devise::SessionsController#create` (gem `app/controllers/devise/sessions_controller.rb` line 19) calls `warden.authenticate!(auth_options)`. `#auth_options` (gem lines 47–48) sets `recall: "devise/sessions#new"`.

`Devise::FailureApp#recall` (gem `lib/devise/failure_app.rb` lines 78–82) then does two things:

1. `flash.now[:alert] = i18n_message(:invalid)` for a navigational format. The gem default (`lib/devise.rb` line 220) is `["*/*", :html, :turbo_stream]`. The local line that would set this is commented (`config/initializers/devise.rb` line 269), so the default stands. HTML and Turbo Drive posts both flash.
2. It re-renders `devise/sessions#new` and forces the status to `Devise.responder.error_status`. That is `:unprocessable_content` (`config/initializers/devise.rb` line 308), so Turbo Drive shows the HTML body instead of treating the response as a failed navigation.

`app/views/devise/sessions/new.html.erb` (lines 1–24) renders the card, the fields, and the links. It does not render a flash and it does not render `devise/shared/error_messages`. The recalled `new` (gem lines 11–12) builds the resource from the submitted params and clears the password, which is why the email remains and the password field is empty. The banner above the heading is the layout’s shared partial, sitting before `yield`.

`app/views/devise/shared/_error_messages.html.erb` line 2 already has `role="alert"`. Sign-up and the password forms render it (`app/views/devise/registrations/new.html.erb` line 3, `app/views/devise/passwords/new.html.erb` line 5, `app/views/devise/passwords/edit.html.erb` line 3). Failed sign-in does not. That partial is a different channel (`resource.errors`), and it still has no focus move.

### “Signed in successfully.” and “Welcome to your wardrobe!”

Both are `flash[:notice]` on the page after a redirect, painted by the same partial.

- Success: gem `SessionsController#create` line 20 calls `set_flash_message!(:notice, :signed_in)`, then redirects (line 23). The copy is `config/locales/devise.en.yml` line 49. Redirect status is `:see_other` (`config/initializers/devise.rb` line 309). `ApplicationController#after_sign_in_path_for` (lines 28–33) sends an unfinished onboarding user to onboarding and everyone else to the wardrobe. The notice is on that next page.
- Welcome: `app/controllers/onboarding/steps_controller.rb` line 120 is `redirect_to wardrobe_path, notice: "Welcome to your wardrobe!"`.

`role="status"` on a banner that is already in the first HTML of a visit is usually silent. These two sentences show up that way: a Turbo Drive (or full) navigation, with the message in the new document. An in-page Turbo Stream update is the case where a status role speaks on its own. The wardrobe “Saved” notice is that second case (`app/controllers/profiles_controller.rb` lines 33–36, `app/controllers/measurements_controller.rb` lines 13–17, `app/views/garments/create.turbo_stream.erb` line 6).

## Proposed fix

Keep one mechanism: the shared partial for the roles, and one Stimulus controller on the existing `#flash` node for focus. No sign-in-only markup.

### Roles in `app/views/shared/_flash.html.erb`

Skip values that are not strings. Devise stores `flash[:timedout] = true` beside the session-expired alert (`FailureApp#redirect`, gem lines 89–93; copy at `devise.en.yml` line 16). The loop would otherwise print the word “true” and, after this change, give it a role. `ActiveSupport::SafeBuffer` is a String, so the HTML alert in `app/controllers/week_plans_controller.rb` lines 30–33 still renders. Keep `<%= message %>` so that link stays HTML.

Render nothing when no string messages remain.

For each remaining message:

- `notice` → `role="status"` and `aria-live="polite"`, matching `app/views/shared/_spinner.html.erb` line 1. Add `tabindex="-1"` so script can focus it. No `autofocus`.
- Every other string key, including `alert` and `avatar_error` → `role="alert"`, `tabindex="-1"`, the `autofocus` attribute, and `data-shared--flash-target="alert"`. `role="alert"` already implies `aria-live="assertive"` and `aria-atomic="true"`. Leave `aria-live` off the alert so it stays consistent with `app/views/devise/shared/_error_messages.html.erb` line 2 and `app/views/garments/_form.html.erb` line 7.

Leave the color rule as it is: only the `alert` key uses `var(--error)`. `avatar_error` stays ink-colored and gains a role because it is a string flash.

Put the roles on the message divs. Leave the outer `mb-4` wrapper without a role. A single live region on `#flash` cannot be assertive for errors and polite for notices at the same time.

### Focus from `#flash`

Add `data-controller="shared--flash"` to the wrapper in `app/views/layouts/application.html.erb` line 52. New file `app/javascript/controllers/shared/flash_controller.js`. `app/javascript/controllers/index.js` already eager-loads `controllers/**/*_controller`, so no manual registration.

The controller’s `connect` (a full visit, including the 422 sign-in re-render and the post-redirect success pages) focuses the first `[role="alert"]` inside `#flash`, or else the first `[role="status"]`. `alertTargetConnected` calls the same helper, so a later `turbo_stream.update("flash", ...)` that inserts an alert also takes focus. A stream that inserts only a notice does not reconnect the controller and does not connect an alert target, so “Saved” stays in the field the person just edited and is announced by `role="status"`.

Focus inside `requestAnimationFrame`. The sign-in email field has `autofocus: true` (`app/views/devise/sessions/new.html.erb` line 5). The flash markup is before `yield`, so an `autofocus` on the alert is the first `[autofocus]` in the document and Turbo Drive’s autofocus pass lands there. The frame is the backup when that pass runs after Stimulus `connect`. Notices do not use `autofocus`; wardrobe and onboarding have no other `autofocus` (the attribute exists only on the four Devise forms), so the controller focus on “Signed in successfully.” and “Welcome to your wardrobe!” stays put.

`#flash` stays the permanent element. Streams keep using `update`, not `replace`. The controller has to remain on the layout node, because the partial is what gets swapped in.

## Files

- `app/views/shared/_flash.html.erb` — roles, `tabindex`, `autofocus` on alerts only, skip non-strings.
- `app/views/layouts/application.html.erb` — line 52, `data-controller="shared--flash"` on `#flash`.
- `app/javascript/controllers/shared/flash_controller.js` — new. Focus the first alert, otherwise the first status, on connect and when an alert target connects.
- `spec/views/shared/_flash.html.erb_spec.rb` — new partial contract.
- `spec/requests/users/sessions_spec.rb` — new. Failed and successful sign-in markup.
- `spec/requests/onboarding/steps_spec.rb` — follow the welcome redirect and assert the status role.
- `spec/controllers/application_controller_spec.rb` — the stream template includes `role="alert"` and still has no `#flash`.
- `features/auth/email_login.feature` — a `@javascript` scenario that focus lands on the alert, and one that lands on the signed-in status.

No change to `app/views/devise/sessions/new.html.erb`. The email `autofocus` stays for a sign-in page with no flash.

## Tests

View spec for the partial:

- `flash[:alert] = "Invalid email or password."` renders `[role="alert"][tabindex="-1"][autofocus]` with that text, and `data-shared--flash-target="alert"`. The partial itself has no `#flash`.
- `flash[:notice] = "Signed in successfully."` renders `[role="status"][aria-live="polite"][tabindex="-1"]` with that text, and the node has no `autofocus` attribute.
- The same for `"Welcome to your wardrobe!"`.
- `flash[:timedout] = true` together with an alert renders the alert once and does not include the text `true`.
- An empty flash renders no `[role]`.
- The rendered partial contains no `id="flash"`.

Request spec, failed sign-in (`POST /users/sign_in` with a real email and a wrong password):

- Status is 422 (`:unprocessable_content`).
- Body has `#flash [role="alert"]` with “Invalid email or password.”
- The email input still carries the submitted address.
- Body has no `#error_explanation` (the other Devise error partial).

Request spec, successful sign-in of an onboarded user: follow the 303 and assert `#flash [role="status"]` with “Signed in successfully.” on the wardrobe page.

`spec/requests/onboarding/steps_spec.rb` “completes onboarding on step 5” already expects `flash[:notice]` to be “Welcome to your wardrobe!” and a redirect to `wardrobe_path`. `follow_redirect!` and assert `#flash [role="status"]` with that sentence.

`spec/controllers/application_controller_spec.rb` already parses the turbo-stream template. Expect `role="alert"` and `tabindex="-1"` on that message, and keep the assertion that the template has no `#flash`.

Cucumber, cuprite (`features/support/env.rb` lines 15–18). Leave the existing rack-test “Wrong password” scenario (`features/auth/email_login.feature` lines 11–14) as the text check. Add `@javascript` scenarios:

- Wrong password: `have_css("#flash [role=alert]:focus", text: "Invalid email or password")`. The `:focus` pseudo waits out the animation frame. Rack-test cannot see it.
- Onboarded user submits the real password: `#flash [role=status]:focus` contains “Signed in successfully.”
- A fresh `GET /users/sign_in` with no flash still focuses the email field (`input#user_email:focus` or the email input), and `#flash [role=alert]` is absent.

Run `bundle exec rspec spec/views/shared/_flash.html.erb_spec.rb spec/requests/users/sessions_spec.rb spec/requests/onboarding/steps_spec.rb spec/controllers/application_controller_spec.rb` and the email-login Cucumber feature.

## Risks

- `role="alert"` plus moving focus can make a Turbo Stream alert be spoken twice (the live region, then the focus). The sign-in failure is a document visit, where the role alone is often silent and the focus is the announcement that matters. The double speech is the stream case (`ApplicationController#handle_application_error`, wardrobe search failures).
- Focusing the notice on a full visit moves the caret to the banner on the wardrobe after sign-in and after “Enter My Wardrobe”. That is what makes those two sentences announced. The next Tab goes into the page.
- The controller must stay on the layout `#flash` and streams must keep using `update`. `replace` removes the controller with the node. The existing spec covers the action name.
- Skipping non-strings drops the “true” banner on session timeout. The alert “Your session expired. Please sign in again to continue.” still shows. Worth one example if a timeout request spec is nearby; there is none today.
- `week_plans_controller.rb` lines 30–33 put a link inside an alert via `safe_join`. Escaping that message, or moving it into an attribute, would show the tags as text. Keep `<%= message %>`. Focusing the div still announces the link text; the link itself is the next tab stop.
- Onboarding step 3 and step 4 print `flash[:alert]` a second time, with no role (`app/views/onboarding/_step_3.html.erb` lines 30–31, `_step_4.html.erb` lines 12–13). The layout copy becomes the alert that takes focus. The inline sentence stays visible. Adding `role="alert"` to those copies as well would announce the same sentence twice. Leave them.
- `app/views/avatars/_upload_form.html.erb` lines 14–15 print `flash[:avatar_error]` again inside the form, with no role. The shared loop will also print it, now as an alert. Same duplicate, same rule: do not add a second alert role on the form copy in this change.

## Out of scope

- `app/views/devise/shared/_error_messages.html.erb`. It already has `role="alert"` and sign-in never renders it. Sign-up and password validation (“Password is too short”, “Email has already been taken”) stay on that partial, still without a focus move.
- Removing the duplicate inline flashes on onboarding steps 3 and 4 and on the avatar upload form.
- Per-screen alerts that are not flashes: garment form errors, receipt and photo-intake errors, search result errors. Those nodes already have `role="alert"`.
- Rewording the Devise strings, or changing the kept email and cleared password on the sign-in form.
- Making `#flash` itself one live region. Per-message roles are the split between alert and status.
