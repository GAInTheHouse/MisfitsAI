# Fix plan: password rules say 8 characters, then also say 6 (#158)

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/158

## Problem

Sign-up (`/users/sign_up`) says the password must be 8 characters. Submitting a 5-character password with a matching confirmation is rejected twice, with “Password is too short (minimum is 6 characters)” and “Password is too short (minimum is 8 characters)”. Account settings (`/users/edit`) says the minimum is 6. A person who follows that hint and chooses 6 or 7 characters fails the 8-character rule.

## Root cause

Two length validators and two hint sources use different floors. The upper bounds differ as well.

1. `User` includes Devise `:validatable` (`app/models/user.rb` lines 6–7). That module validates password length from `config.password_length`. `config/initializers/devise.rb` line 184 sets `config.password_length = 6..128`. Devise 5.0.4 (`Gemfile.lock`) applies it as `validates_length_of :password, minimum: proc { password_length.min }, maximum: proc { password_length.max }, allow_blank: true` (`lib/devise/models/validatable.rb` line 39 in the gem). A 5-character password adds “minimum is 6 characters”. A 7-character password passes this check.

2. The model adds a second check at `app/models/user.rb` line 23: `validates :password, length: { in: 8..72 }, allow_nil: true`. The same 5-character password also adds “minimum is 8 characters”. A 6- or 7-character password fails only this check. `app/views/devise/shared/_error_messages.html.erb` lines 9–10 print every `full_messages` entry, so both sentences show together.

3. The sign-up hint is the literal “8 characters minimum” at `app/views/devise/registrations/new.html.erb` line 14. It does not read `password_length`. Registrations still assign `@minimum_password_length` on `new` and on a failed `create` (`Devise::RegistrationsController` calls `set_minimum_password_length`).

4. There is no `app/views/devise/registrations/edit.html.erb`. `GET /users/edit` renders the Devise 5.0.4 template. Lines 18–19 of that gem file (`app/views/devise/registrations/edit.html.erb`) print `<%= @minimum_password_length %> characters minimum` when the ivar is set. `DeviseController#set_minimum_password_length` (gem `app/controllers/devise_controller.rb` lines 185–187) sets it to `resource_class.password_length.min`, which is 6. That is the account-settings sentence.

The reset-password form already says “8 characters minimum” (`app/views/devise/passwords/edit.html.erb` line 10). `Devise::PasswordsController#edit` (gem line 28) sets the same ivar, and the local template ignores it.

Devise’s maximum is 128 and the model’s maximum is 72. Bcrypt is the encryptor (`config/initializers/devise.rb` lines 237–244, `config.encryptor` left at the default). Bcrypt only hashes the first 72 bytes, so a new password of 73–128 characters already fails the model while Devise would accept it.

## Proposed fix

Use one range, **8..72**. The minimum is 8, matching the sign-up hint and the model. The maximum is 72, matching the model and bcrypt’s input limit.

1. In `config/initializers/devise.rb`, set `config.password_length = 8..72`. Comment that this range is the only password-length rule.

2. Delete `validates :password, length: { in: 8..72 }, allow_nil: true` from `User`. `:validatable` already enforces `password_length`, and it also checks email presence, uniqueness, format, and password confirmation, so that module stays. Leaving the model line in place after the ranges match would still append “minimum is 8 characters” twice.

3. Print `@minimum_password_length` in the two local hints. Those actions already assign it from `password_length.min`, so the visible sentence stays “8 characters minimum” and follows the config if the range changes later.
   - `app/views/devise/registrations/new.html.erb` line 14.
   - `app/views/devise/passwords/edit.html.erb` line 10.
   - Account edit keeps the gem template. After step 1 it renders “8 characters minimum”. A copied edit view would also take on the unstyled form tracked in #115.

### Existing passwords of 6 or 7 characters

`encrypted_password` is a bcrypt digest. The plaintext length is not stored, so no query or migration can list these accounts.

Length validation runs only when a password is being assigned. Devise’s `password_required?` is true for a new record, or when `password` or `password_confirmation` is not nil (`validatable.rb` in the gem, next to the length check). Sign-in uses `valid_password?` and does not re-check length. Raising Devise’s minimum from 6 to 8 does not lock anyone out and does not require a reset.

A new password of 6 or 7 characters already fails the model check. This change makes Devise reject that same range, once.

Passwords already in the repo are 8 characters or longer:

- Factory: `"password123"` (`spec/factories/users.rb` line 6).
- Development demo: `"changeme"` (`db/seeds/demo_user.rb` line 12), which is 8 characters.
- Production demo: at least 12 (`DemoUser::MIN_PRODUCTION_LENGTH`, `db/seeds/demo_user.rb` line 14).
- Google sign-up: `Devise.friendly_token[0, 20]` (`app/models/user.rb` line 29).

## Files to change

- `config/initializers/devise.rb` — line 184, `6..128` becomes `8..72`, with a comment that this is the single length rule.
- `app/models/user.rb` — delete line 23.
- `app/views/devise/registrations/new.html.erb` — line 14 prints `@minimum_password_length`.
- `app/views/devise/passwords/edit.html.erb` — line 10 prints `@minimum_password_length`.
- `spec/requests/password_length_spec.rb` — new request examples under Tests.
- `features/auth/email_signup.feature` — tighten the short-password scenario (lines 15–21).

No new account-edit template, no schema change, and no locale change. Rails’ default message is already “Password is too short (minimum is N characters)”.

## Tests

`features/auth/email_signup.feature` (“Password shorter than 8 characters is rejected”) submits `"short"` (5 characters) and expects `"Password is too short"`. That fragment is inside both current errors, so the scenario stays green while both messages show. Expect `"Password is too short (minimum is 8 characters)"` and add `And I should not see "minimum is 6"`. `I should not see {string}` is already defined in `features/step_definitions/wardrobe_steps.rb` line 159.

Add `spec/requests/password_length_spec.rb`:

- `GET /users/sign_up` includes `8 characters minimum` and does not include `6 characters minimum`.
- `POST /users` with password and confirmation `"short"` (5) re-renders `"Password is too short (minimum is 8 characters)"` once and does not include `"minimum is 6"`. Count the substring so a second copy fails the example.
- The same POST with `"sevench"` (7) returns that single minimum-8 message. This is the account-hint case: Devise’s current 6..128 range would accept it.
- The same POST with `"eightchr"` (8) creates the user.
- `POST /users` with a 73-character password returns `"Password is too long (maximum is 72 characters)"` once. A 72-character password is accepted.
- Signed-in `GET /users/edit` includes `8 characters minimum` and does not include `6 characters minimum`.
- Signed-in `PUT /users` with `current_password` and a new 5-character password returns the single minimum-8 message.
- An existing user saved again without assigning `password` stays valid (change `time_zone` only). That covers a stored 6- or 7-character password: the digest is not rechecked on an unrelated update.

Run `bundle exec rspec spec/requests/password_length_spec.rb` and the email sign-up Cucumber scenario.

## Risks

- Deleting the model validation leaves length enforcement on `:validatable`. Removing that module later would drop the length check together with email uniqueness and password confirmation. The initializer comment is the reminder that `password_length` is the rule.
- Devise uses `allow_blank: true`. The deleted validation used `allow_nil: true`, so a blank string also failed length. After the deletion, a blank password fails Devise’s presence check when a password is required, and the length check is skipped. The form still rejects it.
- Moving Devise’s maximum from 128 to 72 rejects new passwords of 73–128 characters with one “maximum is 72” error. The model already rejected those. Existing digests stay valid at sign-in, including any password bcrypt truncated at 72 bytes.
- ActiveModel counts characters. Bcrypt truncates at 72 bytes. A multibyte password inside 8..72 characters can still be truncated. This plan keeps the character-length check.
- `@minimum_password_length` is assigned by the Devise registrations and passwords controllers on the actions that render these templates, including a failed submit.

## Out of scope

- Restyling `/users/edit`. The form stays the Devise default. Visual cleanup is #115.
- Password rules beyond length (character classes, breach checks, a strength meter).
- Finding, resetting, or emailing accounts that might have a 6- or 7-character password. The digest does not record length, and sign-in keeps working.
- `DemoUser::MIN_PRODUCTION_LENGTH` (12) and the development password `"changeme"`.
- The 20-character password assigned in `User.from_omniauth`.
