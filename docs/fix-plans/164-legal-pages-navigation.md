# Fix plan: Privacy and Terms leave you with no way back

Issue: [#164](https://github.com/GAInTheHouse/MisfitsAI/issues/164)

## Problem

`/privacy` and `/terms` are public pages linked from the signed-out Welcome screen. Each response is only the legal article and a mailto link. There is no misfitAI header, no Sign in, and no link back to Welcome or the wardrobe.

A signed-out visitor has to use the browser Back button. A signed-in person who opens the same URLs loses the header they have on every other page, including Sign out. Signed-in users who have not finished onboarding can still open these URLs, and they lose that header too.

## Root cause

`PagesController` renders both actions with no layout:

```7:13:app/controllers/pages_controller.rb
  def privacy
    render :privacy, layout: false
  end

  def terms
    render :terms, layout: false
  end
```

The views are standalone documents, not fragments. Each one has its own doctype, `<head>`, `<title>`, and a `<style>` block that redefines `:root`:

- `app/views/pages/privacy.html.erb` lines 1–60 (shell and styles); the article is lines 61–116. The only link is the mailto at line 112.
- `app/views/pages/terms.html.erb` lines 1–54 (shell and styles); the article is lines 55–101. The only link is the mailto at line 96.

Because `layout: false` skips `app/views/layouts/application.html.erb`, none of the chrome in that file is rendered:

- Signed-in header, wordmark, nav, and Sign out: lines 25–43.
- Signed-out header: lines 45–48. This header is a non-link `<p>misfitAI</p>`. It has no Welcome link and no Sign in link.
- Mobile tab bar: lines 56–63, signed-in only.

The links that land people here are on the signed-out home only:

```14:16:app/views/home/show.html.erb
  <p class="text-center text-xs text-[var(--muted)]">
    <%= link_to "Privacy", privacy_path, class: "underline" %> · <%= link_to "Terms", terms_path, class: "underline" %>
  </p>
```

Routes are `config/routes.rb` lines 11–12 (`pages#privacy`, `pages#terms`). `HomeController#show` (`app/controllers/home_controller.rb` lines 7–11) renders that screen only when signed out. A signed-in visit to `root_path` redirects through `after_sign_in_path_for` (`app/controllers/application_controller.rb` lines 28–33) to `wardrobe_path` or, when onboarding is enabled and unfinished, to `onboarding_path`.

These URLs stay reachable on purpose:

- `PagesController` line 4 skips `authenticate_user!`, so signed-out visitors are not sent to the login page. `ApplicationController` lines 6–7 would otherwise require a user.
- `PagesController` line 5 skips `require_onboarding!`. `ApplicationController#require_onboarding!` also returns immediately for this controller (line 39). With onboarding enabled, a signed-in user whose `onboarding_completed_at` is blank is redirected to `onboarding_path` (lines 36–52) on other pages. That redirect does not apply here, so an incomplete user can open Privacy and Terms.

`spec/requests/pages_spec.rb` lines 6–20 lock in the current behavior: both pages return 200, and the body must not include `"stylesheet"`. That assertion passes only because the layout, which calls `stylesheet_link_tag` at `application.html.erb` line 11, is not used. The strings `"MisfitAI Privacy Policy"` and `"MisfitAI Terms of Service"` come from the `<title>` tags in the standalone heads (privacy line 6, terms line 6), not from the visible headings. The visible headings are `"Privacy Policy"` (privacy line 63) and `"Terms of Service"` (terms line 58).

Test env turns onboarding off (`config/features.yml` line 15). Development and production inherit `onboarding: true` (line 2). A request spec that does not turn the flag on will not catch a regression of the onboarding skip.

## Proposed fix

Render both pages in the application layout. Do not add a second legal layout. The signed-in header has to stay the one in `application.html.erb` (lines 25–43 and 56–63). A copy would drift.

Keep both skips on `PagesController` (`authenticate_user!` and `require_onboarding!`) and keep the `is_a?(PagesController)` guard in `require_onboarding!`. Public visitors and signed-in incomplete users must still get 200.

1. In `PagesController#privacy` and `#terms`, stop passing `layout: false`. The default application layout is the right one. Empty actions are enough.

2. Turn each view into a fragment that `yield`s into `<main>`. Delete the doctype, `<html>`, `<head>`, `<style>`, and `<body>` wrappers. Leave the article copy, the “Last updated” line, and the mailto address unchanged.

   Do not keep the `<style>` block inside the fragment. It sets the same `:root` custom properties the app already defines in `app/assets/tailwind/application.css` lines 12–28 (`--bg`, `--panel`, `--ink`, `--muted`, `--line`). A style tag in the yielded body would restyle the header as well as the article. Content Security Policy allows inline styles (`config/initializers/content_security_policy.rb` line 17), so the browser would not block that. Restyle the article with the classes the home screen already uses (`rounded-[var(--radius-lg)]`, `border`, `var(--panel-strong)`, `var(--line)`, `var(--muted)`).

3. Give each fragment a document title via `content_for :title` (`"MisfitAI Privacy Policy"` and `"MisfitAI Terms of Service"`). In `application.html.erb` line 4, replace the hardcoded title with `content_for(:title).presence || "misfitAI"`. Pages that set nothing keep today’s title.

4. Add a shared partial, `app/views/pages/_return_links.html.erb`, rendered at the top of both articles. Do not use `request.referrer`. A direct visit, a new tab, or a jump from Privacy to Terms has no useful referrer, and an outside referrer would leave the product.

   - Signed out: `link_to "Back to Welcome", root_path` and `link_to "Sign in", new_user_session_path`. `root_path` renders Welcome for a signed-out user (`HomeController#show`). Welcome already contains Sign in; the extra Sign in link covers the case where someone looks for it on the legal page itself. The signed-out layout header stays a non-link wordmark, including on Welcome. Do not change that header in this fix.
   - Signed in: `link_to "Home", root_path`. `HomeController#show` then redirects to the wardrobe when onboarding is complete, and to onboarding when it is not (`after_sign_in_path_for`). Label this “Home”, not “Back to wardrobe”, so an incomplete user is not promised the wardrobe. The restored header is the real navigation: wordmark to `root_path`, Wardrobe / Calendar / Outfits / Profile, and Sign out. On a small screen the bottom tabs are there too.

5. Leave `app/views/home/show.html.erb` as it is. The Privacy and Terms links are already correct.

## Files

- `app/controllers/pages_controller.rb` — drop `layout: false`. Keep both `skip_before_action` lines.
- `app/views/pages/privacy.html.erb` — fragment plus `content_for :title`. Same legal copy.
- `app/views/pages/terms.html.erb` — fragment plus `content_for :title`. Same legal copy.
- `app/views/pages/_return_links.html.erb` — new. Signed-out links to Welcome and Sign in; signed-in link to `root_path` labeled Home.
- `app/views/layouts/application.html.erb` — title fallback only (line 4).
- `spec/requests/pages_spec.rb` — replace the “without the app layout” examples.

Do not change `app/controllers/application_controller.rb`. The PagesController guard at line 39 stays.

## Tests

Update `spec/requests/pages_spec.rb`. Request specs already use `sign_in` and `create(:user)` (see `spec/requests/home_spec.rb` and `spec/factories/users.rb`).

Signed out, for both `privacy_path` and `terms_path`:

- 200.
- Body includes the visible heading (`"Privacy Policy"` or `"Terms of Service"`), the existing mailto `misfitai2000@gmail.com`, and the matching `<title>` string.
- Body includes `"Back to Welcome"` pointing at `root_path`, and `"Sign in"` pointing at `new_user_session_path`.
- Body includes the layout stylesheet and does not include `"Sign out"`.
- Exactly one `<!DOCTYPE` in the response. A second one means the old document shell was nested inside the layout.

Signed in and onboarded (`create(:user, :onboarded)`), for both paths:

- 200, not a redirect.
- Body includes `"Sign out"` and `"Wardrobe"`.
- Body includes `"Home"` pointing at `root_path`.
- Body still includes the legal heading and the mailto.

Signed in and not finished (`create(:user, :new_user)`), for both paths:

- Stub the flag the way other specs stub features: `allow(Feature).to receive(:enabled?).and_call_original` and `allow(Feature).to receive(:enabled?).with(:onboarding).and_return(true)`. Test env has `onboarding: false`, so without the stub a 200 does not prove the skip.
- 200, not a redirect to `onboarding_path`.
- Body includes `"Sign out"`.

Leave `spec/requests/home_spec.rb` alone. It already covers signed-out Welcome and the signed-in redirect to the wardrobe.

## Risks

- Deleting `layout: false` without stripping the document shell nests a second `<html>` inside `<main>` and lets the inner `:root` rules override the app tokens for the whole page, header included.
- Removing `skip_before_action :authenticate_user!` sends every signed-out visitor to the login page. These URLs are linked from the first screen and must stay public.
- Removing either onboarding skip (`PagesController` line 5 or `ApplicationController` line 39) sends incomplete signed-in users to onboarding before the article renders. That only shows up when `Feature.enabled?(:onboarding)` is true, which is the production default and not the test default.
- Incomplete signed-in users will see the setup stepper. `show_setup_stepper?` (`app/helpers/application_helper.rb` lines 4–6) is true whenever onboarding is on and `onboarding_completed_at` is blank, and the layout renders it at line 44. `Navigation.build` only reads progress, so it is safe to call here. Calendar and Outfits still bounce an incomplete user to onboarding. Wardrobe (`controller_path` `"garments"`) and Profile are on the allowlist in `require_onboarding!` (lines 43–48). That is the same chrome as the rest of the app. Do not special-case legal pages to hide it.
- A signed-in “Back to wardrobe” label is wrong for someone `after_sign_in_path_for` sends to onboarding. Use “Home”.
- Changing the signed-out wordmark in the layout into a link would also change Welcome. Keep that header as it is and put the return links in the partial.

## Out of scope

- Rewriting the policy or terms, the “Last updated” dates, or the contact address.
- Adding Privacy or Terms to the signed-in nav or the mobile tab bar.
- Linking the signed-out wordmark, or adding Sign in to the global signed-out header.
- A dedicated legal layout.
- Changing which controllers `require_onboarding!` allows.
- Remembering the previous page with the referrer.
