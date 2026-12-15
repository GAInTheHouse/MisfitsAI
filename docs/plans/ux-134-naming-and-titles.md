# UX #134 — Names and page titles

Issue: [GAInTheHouse/MisfitsAI#134](https://github.com/GAInTheHouse/MisfitsAI/issues/134)

This is a copy and document-title fix. Do not rename routes, models, or stored gender keys.

## Problem

Signed-in chrome uses different words for the same things, and almost every browser tab is titled only `misfitAI`.

1. The header nav (desktop and phone), the setup stepper, and the back links say **Calendar**. The page they open is headed **Week Plan**. The back link and the heading read as two features.
2. The header prints the profile gender with `humanize` (**Male** / **Female** / **Other**). Profile radios use the same words. Wardrobe search says **Any / Men / Women**. Onboarding says **Women's / Men's / Non-binary** for the same `female` / `male` / `other` values.
3. The application layout hardcodes `<title>misfitAI</title>`. Several views already set `content_for :title`, and the layout never renders it, so Wardrobe, Week Plan, Outfits, and Profile all share one tab name. History and screen-reader window names cannot tell those tabs apart.
4. The wordmark in the header is **misfitAI**. Privacy and Terms are standalone documents titled and written as **MisfitAI**. Onboarding's unused title string is a third spelling, **MisfitsAI**.

The 404 tab does change. `ApplicationController#handle_not_found` renders `public/404.html` with `layout: false`, and that file has its own `<title>`. Privacy and Terms do the same (`PagesController`, `layout: false`).

## Recommendation

Use **Calendar** as the only user-facing name for this page.

The nav, the phone tab, the stepper, `← Calendar`, and `Go to Calendar` already say Calendar. **Week Plan** appears only as the `<h1>` and the unused `content_for` in `app/views/week_plans/show.html.erb`. Change those two strings to Calendar so the heading matches the control the user clicked. Leave the `week_plan` route, the `WeekPlan` model, and the button **Connect Google Calendar** (that names Google's product, not this page). Leave the wardrobe line "Next: plan your week"; it is an instruction, not a page name.

Use **Men / Women / Other** as the only words for a person's gender.

Search already says Men and Women, which is the clothing-department language this app uses for garments (`men` / `women`). Header and profile should show those words. **Any** stays on search only: it means "do not filter," not a gender. Do not relabel search to Male/Female. That would fight the garment keys and the pills users already see.

Keep stored values as they are:

| Record | Keys | Visible label |
| --- | --- | --- |
| `UserProfile#gender` | `female`, `male`, `other` | Women, Men, Other |
| `Garment#gender` and search | `men`, `women` (`unisex` on garments) | Men, Women (search also has Any) |

`Planner::RecommendationEngine#apply_gender_filter` and `Shopping::GapAnalyzer#mapped_gender` map `male` → men's clothes and `female` → women's clothes. A label-only change leaves that mapping alone. Do not rewrite `UserProfile::GENDERS` to `men` / `women`.

Use **misfitAI** as the only product spelling in the app UI, including Privacy and Terms. The logo in `app/views/layouts/application.html.erb` is the source of that spelling.

Document titles use the page name, then the wordmark: `Wardrobe · misfitAI`. A page with no name stays `misfitAI`.

## Root cause

**Calendar vs Week Plan**

- `app/views/layouts/application.html.erb` lines 34 and 59: nav links "Calendar".
- `app/views/shared/_stepper.html.erb` line 7: stepper "Calendar".
- `app/views/outfits/index.html.erb` lines 9 and 19: "← Calendar" and "Go to Calendar".
- `app/views/today_outfits/show.html.erb` line 29: "Go to Calendar".
- `app/views/week_plans/show.html.erb` lines 1 and 5: `content_for :title, "Week Plan"` and `<h1>Week Plan</h1>`.
- `features/planner/week_plan.feature` line 11 asserts the heading text "Week Plan".

**Gender**

- `app/models/user.rb` `gender_label` is `profile.gender.humanize`, rendered in the header at `app/views/layouts/application.html.erb` line 39. `male` becomes "Male".
- `app/views/profiles/_personal.html.erb` loops `UserProfile::GENDERS` (`female`, `male`, `other` in `app/models/user_profile.rb`) and prints `g.humanize`.
- `app/views/onboarding/_step_0.html.erb` hardcodes `Women's` / `Men's` / `Non-binary` for the same three keys.
- `app/views/wardrobe/searches/_form.html.erb` hardcodes Any / Men / Women.
- `config/options.yml` has `genders` (Female / Male / Other) and `garment_gender` (Men / Women / Unisex). Nothing calls `Options.fetch` for either key, so the YAML cannot keep the screens in sync.

**Titles**

- `app/views/layouts/application.html.erb` line 4 is a fixed `<title>misfitAI</title>`. There is no `yield :title` and no `content_for(:title)`.
- These views set a title the layout drops: `week_plans/show.html.erb`, `outfits/index.html.erb`, `outfits/show.html.erb`, `today_outfits/show.html.erb`, `avatars/show.html.erb`, `onboarding/show.html.erb` ("Welcome to MisfitsAI").
- Full pages with an `<h1>` and no `content_for :title` include `garments/show.html.erb` (Wardrobe, via `garments/_status.html.erb`), `profiles/show.html.erb`, `wardrobe/searches/new.html.erb`, `wardrobe/searches/create.html.erb`, `shop_recommendations/index.html.erb`, `wear_histories/show.html.erb`, `garments/new.html.erb`, and `home/show.html.erb`.
- Devise pages pass a heading into `app/views/devise/shared/_card.html.erb` and never set a document title.
- `app/controllers/application_controller.rb` `handle_not_found` renders `public/404.html` with `layout: false`. That file's `<title>` is why the 404 tab changes.
- `app/controllers/pages_controller.rb` renders privacy and terms with `layout: false`. Titles and the product name live in `app/views/pages/privacy.html.erb` and `app/views/pages/terms.html.erb`. `spec/requests/pages_spec.rb` asserts the old "MisfitAI …" title strings.

## Proposed change

1. In `week_plans/show.html.erb`, set the `content_for` and the `<h1>` to **Calendar**. Do not edit the nav, stepper, or back links. Update the Cucumber step that expects "Week Plan".
2. Add one label map and use it everywhere a person gender is shown. Update `config/options.yml` `genders` to `Women`, `Men`, `Other` (keys unchanged) and read those labels through `Options.fetch(:genders)`. `User#gender_label` and the profile radios both use that map, so the header cannot drift from the form. Onboarding step 0 uses the same labels under the existing "I dress for" prompt (`Non-binary` becomes **Other**). Search pills stay Any / Men / Women; point the Men and Women strings at the same labels if that is a small change, and do not add Unisex to search.
3. In the application layout, replace the fixed title with the page name plus the wordmark:

   `page · misfitAI` when `content_for :title` is present, otherwise `misfitAI`.

   A helper such as `document_title` in `app/helpers/application_helper.rb` keeps the separator in one place. Views keep passing the page name only. Do not put `misfitAI` inside `content_for`, or the tab becomes `Welcome to MisfitsAI · misfitAI`.

4. Set `content_for :title` on every application-layout page that lacks one, using the visible heading (or the nav label when the heading is a sentence):

   | View | Title |
   | --- | --- |
   | `garments/show.html.erb` | Wardrobe |
   | `profiles/show.html.erb` | Profile |
   | `wardrobe/searches/new.html.erb` | Search |
   | `wardrobe/searches/create.html.erb` | Search results |
   | `shop_recommendations/index.html.erb` | Shop |
   | `wear_histories/show.html.erb` | Laundry & Wear History |
   | `garments/new.html.erb` | Add garment |
   | `home/show.html.erb` | Welcome |
   | `onboarding/show.html.erb` | Welcome (replace "Welcome to MisfitsAI") |
   | `devise/shared/_card.html.erb` | the `title` local already passed in (Log in, Sign up, Forgot password?, Change your password) |

   Keep existing titles on outfits, today's outfits, and avatar. Change the week-plan title to Calendar. Receipt and photo-intake templates that render a full page should get a title from their heading in the same pass.

5. Privacy and Terms: titles become `Privacy Policy · misfitAI` and `Terms of Service · misfitAI`. Replace the product name **MisfitAI** in those two templates with **misfitAI**. Do not rewrite the policy text beyond that spelling. Update `spec/requests/pages_spec.rb`. Leave `public/404.html` and the other static error pages on their own titles.

Out of scope: `app/views/pwa/manifest.json.erb` ("Misfit"), `README.md`, `docs/runbook.md`, and the `misfitAI-image-import` user agent. They are not the signed-in chrome this issue describes.

## Files to touch

- `app/views/layouts/application.html.erb` — document title only. Nav and logo stay.
- `app/helpers/application_helper.rb` — `document_title`, if extracted.
- `app/views/week_plans/show.html.erb` — heading and `content_for`.
- `app/models/user.rb` — `gender_label`.
- `config/options.yml` — `genders` labels.
- `app/views/profiles/_personal.html.erb`
- `app/views/onboarding/_step_0.html.erb`
- `app/views/onboarding/show.html.erb` — title string.
- `app/views/wardrobe/searches/_form.html.erb` — only if Men/Women are read from the shared labels.
- Page templates listed in the table above, plus `app/views/devise/shared/_card.html.erb`.
- `app/views/pages/privacy.html.erb`, `app/views/pages/terms.html.erb`
- `spec/requests/pages_spec.rb`
- `features/planner/week_plan.feature`
- `features/profile/profile.feature` — steps that choose the visible labels "Female" and "Male" (`features/step_definitions/profile_steps.rb` uses `choose`, which matches the label).

Do not change `app/services/planner/recommendation_engine.rb` or `app/services/shopping/gap_analyzer.rb` if keys stay `female` / `male`.

## Risks

- `features/profile/profile.feature` clicks "Female" and "Male". Those scenarios fail until the feature strings match the new labels. Onboarding's Cucumber step clicks the radio **value** (`female`), so the label change does not break it.
- `features/planner/week_plan.feature` fails until it expects "Calendar". "Monday" is still on the page, so a loose "I should see Calendar" can also match the nav. Assert the heading, not just any occurrence of the word.
- Changing profile keys to `men` / `women` would make `apply_gender_filter` stop excluding the opposite department (`when "male"` / `when "female"`). Labels only.
- Replacing onboarding's "Non-binary" with "Other" is a visible wording change. It matches the profile option and the stored `other` key. Do not invent a new key.
- Turbo Drive updates the tab from the layout `<title>` on full visits. A `content_for` inside a partial that is only turbo-stream replaced (for example `garments/_status`) will not change the current tab. Set titles on the full-page template.
- Putting the wordmark in both the view and the layout doubles it. Onboarding's current string would do that if left as "Welcome to MisfitsAI".
- Privacy and Terms stay outside the layout. Editing them does not fix app tabs, and the layout change does not fix their titles. Both edits are required. `pages_spec` also asserts the body does not include the app stylesheet; keep `layout: false`.

## Test plan

- Request spec for `GET /week_plan`: body has an `<h1>` of Calendar, `<title>Calendar · misfitAI</title>`, and no "Week Plan" heading. Nav text Calendar is still present.
- Request specs for the signed-in pages from the issue: Wardrobe, Outfits, and Profile titles are `Wardrobe · misfitAI`, `Your Outfits · misfitAI`, and `Profile · misfitAI`. Search new and results follow the same pattern.
- Helper or request spec: a page with no `content_for :title` is exactly `misfitAI`. A page that sets one does not produce `misfitAI · misfitAI`.
- `GET /privacy` and `GET /terms`: titles and the product name use misfitAI, status is 200, and the app layout stylesheet is still absent.
- `GET` a missing path: response body still includes the `public/404.html` title, not a bare misfitAI title from the application layout.
- Profile with `gender: "male"`: header fragment includes `Men` and does not include a standalone `Male`. Personal radios render Men, Women, and Other and still submit `male` / `female` / `other`.
- Onboarding step 0 renders Men, Women, and Other.
- Search form still renders Any, Men, and Women.
- Cucumber: `features/planner/week_plan.feature`, `features/profile/profile.feature` (personal save and discard), and the onboarding gender step.
- Manual at 1280px: open Calendar and confirm the underlined nav item and the heading are both Calendar and the tab is `Calendar · misfitAI`. Open Wardrobe, Outfits, and Profile in separate tabs and confirm four distinct titles. Compare the header gender chip with Profile and with search Any / Men / Women. Open Privacy and confirm the tab and the first sentence say misfitAI.
