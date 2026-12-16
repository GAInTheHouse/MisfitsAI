# misfitAI — Final Submission

Personal wardrobe planner SaaS: digitize a closet from photos, receipts or search, sync the week from Google Calendar, get weather- and laundry-aware outfit recommendations with AI-written explanations, preview outfits on an illustrated avatar, and see which pieces the wardrobe is missing.

## Team

| Name | UNI |
|------|-----|
| Gautam Agarwal | ga2726 |
| Markos Bontozoglou | mb5644 |
| Taha Lahlou | tl3386 |
| Ashton Lollis | adl2199 |

## Links

| Resource | URL |
|----------|-----|
| **Heroku (live product)** | https://misfits-ai-demo-5e25da632c7b.herokuapp.com/ |
| **Health check** | https://misfits-ai-demo-5e25da632c7b.herokuapp.com/up |
| **GitHub** | https://github.com/GAInTheHouse/MisfitsAI |
| **CI (tests + merged coverage)** | https://github.com/GAInTheHouse/MisfitsAI/actions/workflows/ci.yml |
| **Demo video** | https://youtu.be/VHTmNz78-uU |

## Product summary (complete features)

1. **Account** — Email/password and Google sign-in; account settings (email, password, delete account); per-user data; time zone drives the week and weather location.
2. **Wardrobe** — Manual add, image search, photo AI, receipts, onboarding starter catalog; edit, filter, hide, delete, retry images.
3. **Wardrobe from your own photos** — Save a few photos of your face, upload pictures of yourself, and the app finds the clothes you are wearing and lists each piece once for review.
4. **Laundry & wear history** — Confirming an outfit records wears; garments enter laundry at their wash threshold and stay out of recommendations while clean pieces are available.
5. **Week plan** — Seven-day view, demo week, manual event types, Google Calendar sync with reconnect when OAuth expires.
6. **Outfits** — Rule-based recommendations per event type; Mon–Sun tabs; streamed LLM explanations with template fallback; hide/regenerate; missing-slot and limited-wardrobe banners.
7. **Full-day planning** — Today timeline with a separate outfit per part of the day; “I wore this” keeps the day's outfits when regenerating.
8. **Weather** — OpenWeatherMap by user city (stubbed in tests); conditions shown on the planner pages, and outerwear is left off on hot days.
9. **Shop** — Finds gaps in the wardrobe and recommends pieces to fill them; mark as purchased or dismiss.
10. **Profile & onboarding** — Sizes with US/UK/EU shoe systems, metric or imperial measurements, style preferences; guided onboarding.
11. **Avatar & On Me** — Illustrated avatar from a selfie or saved face photos; outfit preview on the avatar.
12. **Admin metrics** — `GET /api/metrics` and `GET /admin/metrics` with `X-Analytics-Key` (covered in RSpec, not Cucumber).

Stack: Ruby 3.3.14, Rails 8, Hotwire, PostgreSQL, Solid Queue, Vertex AI (fake adapter in CI/test), Cucumber + RSpec, Heroku.

### What changed since iteration 2

- **Shop:** purchase recommendations based on wardrobe gaps ([#81](https://github.com/GAInTheHouse/MisfitsAI/pull/81))
- **Wardrobe from your own photos:** saved face photos, photo-library upload, and an avatar drawn from those photos ([#89](https://github.com/GAInTheHouse/MisfitsAI/pull/89), [#90](https://github.com/GAInTheHouse/MisfitsAI/pull/90), [#94](https://github.com/GAInTheHouse/MisfitsAI/pull/94))
- **Photo upload:** several outfit photos at once, with upload progress ([#93](https://github.com/GAInTheHouse/MisfitsAI/pull/93), [#114](https://github.com/GAInTheHouse/MisfitsAI/pull/114))
- **Image generation:** calls are spaced and retried to stay under the model's rate limit, so fewer images fail during a large upload ([#114](https://github.com/GAInTheHouse/MisfitsAI/pull/114))
- **Garment editing** ([#141](https://github.com/GAInTheHouse/MisfitsAI/pull/141)) and an **account settings page** ([#146](https://github.com/GAInTheHouse/MisfitsAI/pull/146))
- **Sizing:** shoe size systems ([#80](https://github.com/GAInTheHouse/MisfitsAI/pull/80)) and metric/imperial measurements ([#82](https://github.com/GAInTheHouse/MisfitsAI/pull/82), [#185](https://github.com/GAInTheHouse/MisfitsAI/pull/185))
- **Weather on planner pages** ([#144](https://github.com/GAInTheHouse/MisfitsAI/pull/144))
- **Usability and accessibility pass** across onboarding, wardrobe, planner and mobile navigation: clearer labels and error messages, loading states, screen-reader names, friendly 404
- **Tests:** 162 Cucumber scenarios (was 130) and 98.35% merged line coverage

---

## How to run locally

Prerequisites: Ruby 3.3.14, Bundler, PostgreSQL 16, libvips, and Google Chrome (for the `@javascript` Cucumber scenarios).

```bash
git clone https://github.com/GAInTheHouse/MisfitsAI.git
cd MisfitsAI
createdb misfit_development misfit_test
bundle install
cp .env.example .env
bin/rails db:migrate db:seed
bin/dev
```

Open http://localhost:3000. Sign up, or use the seeded local account `demo@misfit.ai` / `changeme` (local only; it does not exist on Heroku).

The default `AI_ADAPTER=fake` in `.env` uses fixed AI responses and placeholder images, so no API keys or billed calls are needed.

---

## How to test

```bash
RAILS_ENV=test bin/rails db:prepare tailwindcss:build
AI_ADAPTER=fake bundle exec rspec
AI_ADAPTER=fake bundle exec cucumber
```

**Latest CI on `main`** ([run](https://github.com/GAInTheHouse/MisfitsAI/actions/runs/49711305223)):

| Suite | Result | Line coverage |
|-------|--------|---------------|
| RSpec | 1,341 examples, 0 failures | 97.52% |
| Cucumber | 162 scenarios, 0 failures | 78.65% |
| **Merged (RSpec + Cucumber)** | | **98.35%** (4,415 / 4,489 lines) |

To measure coverage locally, prefix either command with `COVERAGE=true`. The merged HTML report is in [`submissions/coverage-report/index.html`](coverage-report/index.html), and every CI run uploads a fresh one as the **coverage-report** artifact.

---

## User stories (Cucumber)

Stories are in [`features/`](../features/). **User-facing scenarios:** 156 (162 total minus 6 `@harness` infrastructure scenarios).

| Area | Feature files | Scenarios |
|------|----------------|-----------|
| Auth | `email_signup`, `email_login`, `google_sign_in`, `account_settings` | 14 |
| Wardrobe | `manage`, `manual_add`, `search`, `photo_intake`, `laundry_and_wear_history` | 51 |
| Receipts | `receipts` | 10 |
| Planner | `week_plan`, `outfits`, `calendar_sync`, `full_day_plan`, `end_to_end`, `weather_outfits` | 32 |
| Onboarding & profile | `onboarding`, `profile` | 25 |
| Avatar | `avatar`, `outfit_on_me` | 12 |
| Navigation | `stepper`, `phone_nav` | 10 |
| Security (product) | `authorization` | 2 |
| **User stories total** | 23 feature files | **156** |
| Harness (not user stories) | `harness/test_harness` | 6 |

Example story (full-day planning):

```gherkin
Feature: Full-day outfit planning
  As someone with several different events in one day
  I want an outfit for each part of my day, and to know when to change
  So that I'm dressed right from the morning workout to the evening dinner
```

---

## RSpec tests

128 spec files in [`spec/`](../spec/), covering:

- **Services** — recommendation engine, week and full-day planner, calendar sync, weather, search ranking, receipt parsing, photo intake, shopping gap analysis, measurement conversion
- **Requests** — every main page and form, authorization between users, login rate limits, metrics
- **Jobs** — garment images, photo extraction, outfit explanations, avatar and outfit previews, rate-limit retries
- **Models, seeds and infrastructure** — validations, encryption, demo account rules, production configuration

---

## Manual smoke on Heroku

1. Open the [deployment URL](https://misfits-ai-demo-5e25da632c7b.herokuapp.com/).
2. Create an account and complete onboarding.
3. **Wardrobe** — Add a top and a bottom with **Generate a product image** unchecked (fastest path), or add via search for a real product photo. Generated images arrive about 35 seconds apart because of the model's rate limit.
4. **Calendar** — Load the demo week and **Generate outfits**.
5. **Outfits** — Check Mon–Sun cards and explanations.
6. **Today's outfits** — Confirm **I wore this**; open wear history and laundry when thresholds hit.
7. **Shop** — Review the pieces suggested for wardrobe gaps.
8. Optional: Google Calendar sync, photos of you, receipts, avatar / On Me.

---

## Deployment

| Item | Detail |
|------|--------|
| App URL | https://misfits-ai-demo-5e25da632c7b.herokuapp.com/ |
| Platform | Heroku, Rails 8, Puma, Solid Queue in-process, Heroku Postgres, images on Google Cloud Storage |
| Migrations | Run automatically in the Heroku release phase ([`Procfile`](../Procfile)) |
| Tests in CI | RuboCop, Brakeman, bundler-audit, RSpec + Cucumber + merged SimpleCov |

Operational notes: [docs/runbook.md](../docs/runbook.md), [docs/google-cloud-setup.md](../docs/google-cloud-setup.md)

---

## CourseWorks comment (copy/paste)

```
Team: Gautam Agarwal (ga2726), Markos Bontozoglou (mb5644), Taha Lahlou (tl3386), Ashton Lollis (adl2199)
Product: misfitAI — AI wardrobe planner (Rails 8 SaaS)
Heroku: https://misfits-ai-demo-5e25da632c7b.herokuapp.com/
GitHub: https://github.com/GAInTheHouse/MisfitsAI
Demo video: https://youtu.be/VHTmNz78-uU
Tests: 156 Cucumber user scenarios + 1,341 RSpec examples, all passing; 98.35% merged line coverage (submissions/coverage-report). Run locally with AI_ADAPTER=fake.
Submission README: submissions/final.md
```
