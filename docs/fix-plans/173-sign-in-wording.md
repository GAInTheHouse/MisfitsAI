# Issue 173: Sign in / Create account wording

GitHub: [GAInTheHouse/MisfitsAI#173](https://github.com/GAInTheHouse/MisfitsAI/issues/173)

Fix plan only. Do not change routes, Devise path helpers, or i18n keys.

## Problem

Signed-out home already uses one pair of words: **Sign in** and **Create account**. The forms those links open use a different pair: **Log in** and **Sign up**.

A visitor who chooses Sign in lands on a page headed "Log in" whose submit button also says "Log in". A visitor who chooses Create account lands on a page headed "Sign up" whose submit button says "Sign up", and the link back to the other form says "Log in". The two screens feel like different products.

## Root cause

The mismatch is hardcoded copy in three Devise templates. The card partial prints whatever `title` it is given; it does not look up a translation.

`app/views/devise/shared/_card.html.erb` line 3 renders `<h1><%= title %></h1>`.

`config/locales/devise.en.yml` does **not** supply these headings or buttons. `config/locales/en.yml` has no sign-in or sign-up copy. There is no other user-facing "Log in" or "Sign up" in `app/views`.

Welcome page, already correct (no edit):

- `app/views/home/show.html.erb` line 8: link text `Sign in`
- `app/views/home/show.html.erb` line 9: link text `Create account`

Strings that disagree:

| File | Line | Visible text | Where it shows |
| --- | --- | --- | --- |
| `app/views/devise/sessions/new.html.erb` | 1 | title `Log in` | Heading on `/users/sign_in` |
| `app/views/devise/sessions/new.html.erb` | 20 | submit `Log in` | Submit button on `/users/sign_in` |
| `app/views/devise/registrations/new.html.erb` | 1 | title `Sign up` | Heading on `/users/sign_up` |
| `app/views/devise/registrations/new.html.erb` | 22 | submit `Sign up` | Submit button on `/users/sign_up` |
| `app/views/devise/shared/_links.html.erb` | 3 | link `Log in` | Shown when the controller is not `sessions`: create-account, forgot-password, and change-password |
| `app/views/devise/shared/_links.html.erb` | 7 | link `Sign up` | Shown when the controller is not `registrations`: sign-in, forgot-password, and change-password |

The shared partial hides the link for the page you are already on (`controller_name != "sessions"` / `!= "registrations"`). Password pages (`app/views/devise/passwords/new.html.erb`, `app/views/devise/passwords/edit.html.erb`) render the same partial, so both cross-links appear there. Their own headings ("Forgot password?", "Change your password") stay.

`config/locales/devise.en.yml` line 17 is a visible flash, not a heading: `You need to sign in or sign up before continuing.` Other flashes use "sign in" or "signed up" inside status sentences (lines 16, 37, 41–43, 47, 55, 58). Those are not the action labels on the forms.

## Proposed fix

Change only the six visible labels. Keep the path helpers (`new_session_path`, `new_registration_path`, `session_path`, `registration_path`) as they are.

| File | Line | From | To |
| --- | --- | --- | --- |
| `app/views/devise/sessions/new.html.erb` | 1 | `title: "Log in"` | `title: "Sign in"` |
| `app/views/devise/sessions/new.html.erb` | 20 | `f.submit "Log in"` | `f.submit "Sign in"` |
| `app/views/devise/registrations/new.html.erb` | 1 | `title: "Sign up"` | `title: "Create account"` |
| `app/views/devise/registrations/new.html.erb` | 22 | `f.submit "Sign up"` | `f.submit "Create account"` |
| `app/views/devise/shared/_links.html.erb` | 3 | `link_to "Log in"` | `link_to "Sign in"` |
| `app/views/devise/shared/_links.html.erb` | 7 | `link_to "Sign up"` | `link_to "Create account"` |

Leave `app/views/home/show.html.erb` unchanged. After the edit, home, both form headings, both submit buttons, and both cross-links say **Sign in** and **Create account**.

Leave `devise.en.yml` keys and values unchanged. The heading does not come from that file. Do not rewrite "signed up successfully" or "please sign in again" into "Create account".

## Files

Change:

- `app/views/devise/sessions/new.html.erb`
- `app/views/devise/registrations/new.html.erb`
- `app/views/devise/shared/_links.html.erb`

Change in the same commit, because they click the button text:

- `features/auth/email_signup.feature` (lines 12, 20, 29, 37)
- `features/step_definitions/auth_steps.rb` (lines 8 and 15)

Do not change:

- `app/views/home/show.html.erb`
- `app/views/devise/shared/_card.html.erb`
- `app/views/devise/passwords/new.html.erb`
- `app/views/devise/passwords/edit.html.erb`
- `config/locales/devise.en.yml`
- `config/locales/en.yml`
- `features/step_definitions/common_steps.rb` (the `"sign up"` page alias is step language, not rendered UI)

## Tests

Cucumber matches the visible button, so these must move with the labels:

- `features/auth/email_signup.feature`: four steps `And I click "Sign up"` become `And I click "Create account"`.
- `features/step_definitions/auth_steps.rb` line 8: `click_button "Sign up"` becomes `click_button "Create account"`. That step is `I have just signed up with email`, used by `features/onboarding/onboarding.feature`.
- `features/step_definitions/auth_steps.rb` line 15: `click_button "Log in"` becomes `click_button "Sign in"`. That step is `I sign in as {string} with password {string}`, used by the wrong-password scenario in `features/auth/email_login.feature` line 13.

Leave the step wording `I am on the sign up page` and the map entry `"sign up" => new_user_registration_path` in `features/step_definitions/common_steps.rb` (lines 17–18). Leave feature and scenario titles ("Email sign up", "Sign up with valid details"). Leave RSpec `sign_in` / `login_as`. No request spec asserts "Log in" or "Sign up".

Run:

- `bundle exec cucumber features/auth/email_signup.feature features/auth/email_login.feature features/onboarding/onboarding.feature`

Check by hand, signed out: home buttons, `/users/sign_in` heading and submit, `/users/sign_up` heading, submit, and the "Sign in" link, then `/users/password/new` for both cross-links.

## Risks

- Missing one of the three Cucumber updates fails the suite. The button `value` is what `click_button` and `I click` look for. No controller reads that value.
- Editing `_links.html.erb` also changes the cross-links on forgot-password and change-password. That is the same pair of actions and should match.
- Renaming `/users/sign_in` or `/users/sign_up`, or the helpers `new_user_session_path` and `new_user_registration_path`, would break links, OAuth return paths, and `config/initializers/rack_attack.rb` (it matches `POST /users/sign_in`). Do not rename them.

## Out of scope

- Calendar vs Week Plan, gender labels, and browser-tab titles. Those belong to issue #134 (`app/views/layouts/application.html.erb` still says "Calendar"; the week-plan heading says "Week Plan").
- "Sign out" in `app/views/layouts/application.html.erb` line 40.
- Route names, Devise modules, and i18n key names.
- Flash prose in `config/locales/devise.en.yml`, including line 17 (`sign in or sign up`) and the "signed up successfully" messages.
- Cucumber page aliases, feature titles, handoff docs, and submission notes that say "sign up" in prose.
