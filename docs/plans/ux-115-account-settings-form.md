# Fix plan: account settings form (issue #115)

Issue: [UX][P1] Account settings form has no visible fields or buttons (`/users/edit`).

Do not change update, delete, or password rules. This is a missing view plus a missing link. Devise already serves the page.

## Problem

A signed-in person who opens `/users/edit` sees Devise’s stock “Edit User” page on the gray app background. Email, password, confirmation, and current password have no border, no fill, and no padding, so the password fields look like empty page. “Update” is the same weight as body copy. “Cancel my account” is printed twice (a heading and a control that look the same), under the leftover line “Unhappy?”. The only way off the page is “Back”, which is `javascript:history.back()`.

Profile and the header never link here. The header already links to Profile. Profile does not link to account settings, so there is no way to discover the page.

## Root cause

`GET /users/edit` is the Devise registration edit action. `config/routes.rb` mounts it with `devise_for :users` and `Users::RegistrationsController`. That controller (`app/controllers/users/registrations_controller.rb`) only overrides the post-signup redirects. Edit, update, and destroy stay on `Devise::RegistrationsController`. `User` includes `:registerable` (`app/models/user.rb`), so the route is live.

There is no `app/views/devise/registrations/edit.html.erb`. Rails falls through to Devise 5.0.4’s engine template (`devise (5.0.4)` in `Gemfile.lock`):

- Heading is `Edit <%= resource_name.to_s.humanize %>`, which renders “Edit User”.
- Email is `autofocus: true` and is the only control that looks like a field, because the browser draws a focus ring on it. The other inputs are about a default `size="20"` box (~164×24) with no class.
- Submit is `f.submit "Update"` with no class.
- The template then prints `<h3>Cancel my account</h3>` and `Unhappy?` plus `button_to "Cancel my account", ...`.
- The cancel control already has `data-turbo-confirm`. The page still looks unsafe because the control is not styled as a button.
- `link_to "Back", :back` renders `href="javascript:history.back()"`.

The styled auth pages do not have this gap. `app/views/devise/registrations/new.html.erb`, `app/views/devise/sessions/new.html.erb`, and `app/views/devise/passwords/edit.html.erb` all render inside `devise/shared/card` and put `class: "input"` on fields and `class: "btn-primary"` on the submit.

Those classes are what make a control visible. `app/assets/tailwind/application.css` starts with `@import "tailwindcss"`, which includes Preflight. Preflight sets `border: 0 solid` on every element and `background-color: transparent` on `input` and `button`. `.input` (same file, the component layer) puts back a full-width border, fill, padding, and radius. `.btn-primary` puts back the filled pill. A Devise tag with neither class stays invisible on `--bg` (`#f2f2f0`).

Nothing in the app links to the page. A search for `edit_user_registration` finds no callers. `app/views/profiles/show.html.erb` stacks personal, measurements, style, sizes, and face photos, and stops there. `app/views/layouts/application.html.erb` nav is Wardrobe, Shop, Calendar, Outfits, Profile, and Sign out.

`class="card"` on the profile partials is not a fix to copy. That class is not defined in `app/assets/tailwind/application.css` (it only appears as a private style on the privacy and terms pages). Profile fields look like fields because they use `.input`. The account page has to use `.input` and a panel that actually sets a border, which `app/views/devise/shared/_card.html.erb` and `app/views/shared/_card.html.erb` already do.

## Proposed change

Add `app/views/devise/registrations/edit.html.erb` and one link on Profile. Leave `Users::RegistrationsController` update and destroy behavior as they are.

Account page, same building blocks as sign-up and the password form:

- Render inside `devise/shared/card` with title “Account” (not “Edit User”). The signed-in layout already supplies the app header; this card supplies the panel, heading, and separation the bug report is missing.
- `form_for` `url: registration_path(resource_name)`, `method: :put`, `class: "space-y-4"`.
- Render `devise/shared/error_messages` so a rejected save uses the existing alert.
- Email: label `text-sm font-medium`, `f.email_field` with `class: "input"`, autocomplete `email`, current value left to the model. Keep autofocus so keyboard users land in the first field, now inside a visible box.
- New password and confirmation: same label and `.input` treatment, autocomplete `new-password`. Do not set `required`. Blank means “keep the current password”, which is how Devise’s edit action works. Hint under the password field, in `text-xs text-[var(--muted)]`: leave this blank to keep your password, 8 characters minimum. Hardcode 8. Do not print `@minimum_password_length`. Devise’s `config.password_length` is `6..128` (`config/initializers/devise.rb`), but `User` validates `length: { in: 8..72 }`, and the sign-up form already says 8.
- Current password: `.input`, autocomplete `current-password`, required. Short hint that Devise needs it to save any change.
- Submit “Update” with `class: "btn-primary w-full"`.
- Do not render `devise/shared/links` on this page. For the registrations controller that partial’s first branch is a “Log in” link, which is wrong for someone who is already signed in.
- Replace `link_to "Back", :back` with a real link, “Back to profile”, `profile_path`, styled like the other auth text links (`text-sm`, underline, `underline-offset-2`).

Delete-account block, separate from the update card so it is not the same control as Update:

- One heading, “Delete account”, plus one sentence that this permanently deletes the account and wardrobe.
- One `button_to "Cancel my account"` to `registration_path(resource_name)`, `method: :delete`, `class: "btn-ghost"`, and color `var(--error)` so it is clearly not the primary action.
- Put the confirm on the form the way wardrobe deletes do (`app/views/garments/_garment.html.erb`): `form: { data: { turbo_confirm: "Cancel your account? This cannot be undone." } }`. The gem template’s `turbo_confirm` must not be dropped when the template is replaced. Remove the “Unhappy?” line and the extra “Cancel my account” heading.

Profile entry:

- In `app/views/profiles/show.html.erb`, under the “Profile” `h1`, add a text link “Account” to `edit_user_registration_path`, with muted helper text “Email and password”. Place it above the personal section so it is visible without scrolling. Do not add a header item. Profile is already in the header; this link is the missing step.

Nav state:

- In `ApplicationController#current_nav`, treat paths starting with `/users` like profile (alongside `/profile` and the other entries already in that branch) so the Profile tab stays active on the account page. No other controller change.

Out of scope: restyling every unstyled input in the app, changing Devise password length, and giving Google-only users a way to set a first password. See risks.

## Files to touch

- `app/views/devise/registrations/edit.html.erb` — new. The only new account markup.
- `app/views/profiles/show.html.erb` — Account link under the page heading.
- `app/controllers/application_controller.rb` — `current_nav` only, so `/users/edit` highlights Profile.
- `spec/requests/account_settings_spec.rb` — new request coverage for the link, the visible controls, a successful email change, a rejected save, and account deletion.
- `features/auth/account_settings.feature` — one signed-in Cucumber path from Profile to the form. Existing steps in `features/step_definitions/common_steps.rb` (`I visit`, `I click`, `I should see`) are enough; do not add steps unless a scenario cannot be written with them.

No change to `Users::RegistrationsController`, routes, Tailwind, or the shared auth card.

## Risks

- Cancel is a real `DELETE /users` and Devise destroys the user. Associated wardrobe records use `dependent: :destroy`. The new button must keep `data-turbo-confirm` on the form (or on the submitter). Shipping the view without it makes a one-click delete look like a normal button.
- Password and confirmation must stay optional. Marking them `required` blocks an email-only change.
- Copying `@minimum_password_length` would tell people the minimum is 6, then `User` would reject 6 and 7 character passwords.
- Google sign-in stores a random password (`User.from_omniauth`). Those people do not know a current password, so this form will reject their edits. That is existing Devise `update_with_password` behavior. This issue does not change it. A “Forgot your password?” link can be a follow-up; do not hide the current-password field.
- `User` is not `:confirmable`. `config.reconfirmable = true` does nothing until that module is added. Skip the gem template’s “waiting confirmation” paragraph.
- `sign_in_after_change_password` is left at Devise’s default (`true`). A password change should keep the session. Do not flip it.
- After a successful update, Devise redirects to the signed-in root, and `HomeController#show` sends a signed-in user on to the wardrobe. The flash notice still shows. Leave that redirect alone.
- Do not “fix” Preflight. Other screens depend on `.input` opting in. A global border on every `input` would restyle controls that are intentionally bare (radios, hidden fields, pill inputs).
- `class="card"` on profile sections is currently a no-op in the main stylesheet. Do not use it as the account panel.

## Test plan

Request spec `spec/requests/account_settings_spec.rb`, signed in as `create(:user, :onboarded)` the same way as `spec/requests/profile_sizes_spec.rb`:

- `GET profile_path` body includes an `a` whose text is Account and whose href is `edit_user_registration_path`.
- `GET edit_user_registration_path`:
  - Heading text Account.
  - `input.input` for email (value is the user’s email), password, password confirmation, and current password.
  - Password and password confirmation are not `required`. Current password is `required`.
  - Submit has class `btn-primary` and value Update.
  - A “Back to profile” link points at `profile_path`.
  - Response body has no `javascript:history.back` and no `Unhappy?`.
  - Exactly one control labeled “Cancel my account”, with class `btn-ghost`, and `data-turbo-confirm` on its form.
- `PUT registration_path(:user)` with a new email and the factory current password updates `user.email` and redirects.
- The same request without `current_password` leaves the email unchanged and renders the error partial (`role="alert"` / “Current password”).
- `DELETE registration_path(:user)` removes that user and redirects away from the edit page. Use a dedicated user so the example does not depend on click-confirming the dialog (request specs do not run Turbo’s confirm).

Cucumber `features/auth/account_settings.feature`, background “I am signed in as an onboarded user”:

- Visit `/profile`, see Account, click it, land on `/users/edit`, see Account, see Update, and see the current-password field.
- This scenario is the discoverability check. Class and confirm assertions stay in the request spec, where Nokogiri can see them without a browser screenshot.

Regression, unchanged and expected to pass:

- `features/auth/email_signup.feature`
- `features/auth/email_login.feature`

Manual check on a signed-in session at 1280px: Profile shows Account; `/users/edit` shows four boxed fields, a filled Update button, a separate ghost delete button, and Back to profile goes to `/profile` with a normal URL. Do not rely on the orange focus ring as proof a field exists. The ring is only the autofocus outline on an otherwise unstyled input.
