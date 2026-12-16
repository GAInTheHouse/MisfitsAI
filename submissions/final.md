# misfitAI — Final Submission

Personal wardrobe planner SaaS: digitize a closet, sync the week from Google Calendar, and get outfits matched to each event, the weather and what is clean.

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
| **GitHub** | https://github.com/GAInTheHouse/MisfitsAI |
| **CI (tests + coverage)** | https://github.com/GAInTheHouse/MisfitsAI/actions/workflows/ci.yml |
| **Demo video** | https://youtu.be/VHTmNz78-uU |

## Product summary

1. **Account** — Email/password and Google sign-in; each user sees only their own data.
2. **Wardrobe** — Add garments by hand, image search, photos, receipts or a starter catalog; edit, filter, hide, delete.
3. **Laundry & wear history** — Worn garments go to laundry at their wash limit, and outfits prefer clean pieces.
4. **Week plan** — Seven-day view with Google Calendar sync, manual event types or a demo week.
5. **Outfits** — Recommendations for each day, or each part of a busy day, with AI-written explanations.
6. **Weather** — Local conditions on the planner pages; no outerwear on hot days.
7. **Shop** — Suggests pieces to fill wardrobe gaps.
8. **Profile & onboarding** — Sizes, measurements and style preferences.
9. **Avatar & On Me** — Illustrated avatar with outfit previews.

**New since iteration 2:** Shop, building a wardrobe from photos of yourself, garment editing, account settings, shoe-size systems and imperial units, upload progress, and a usability and accessibility pass.

## How to run locally

Requires Ruby 3.3.14, PostgreSQL 16, libvips, and Google Chrome (for Cucumber).

```bash
git clone https://github.com/GAInTheHouse/MisfitsAI.git
cd MisfitsAI
createdb misfit_development misfit_test
bundle install
cp .env.example .env
bin/rails db:migrate db:seed
bin/dev
```

Open http://localhost:3000 and sign up, or use the local demo account `demo@misfit.ai` / `changeme`. No API keys are needed: AI responses are faked by default.

## How to test

```bash
RAILS_ENV=test bin/rails db:prepare tailwindcss:build
AI_ADAPTER=fake bundle exec rspec
AI_ADAPTER=fake bundle exec cucumber
```

| Suite | Result | Line coverage |
|-------|--------|---------------|
| RSpec | 1,341 examples, 0 failures | 97.52% |
| Cucumber | 162 scenarios, 0 failures | 78.65% |
| **Merged** | | **98.35%** |

Merged coverage report: [`submissions/coverage-report/index.html`](coverage-report/index.html)

## User stories (Cucumber)

In [`features/`](../features/):

| Area | Scenarios |
|------|-----------|
| Auth | 14 |
| Wardrobe | 51 |
| Receipts | 10 |
| Planner | 32 |
| Onboarding & profile | 25 |
| Avatar | 12 |
| Navigation | 10 |
| Security | 2 |
| **User stories total** | **156** |
| Test harness (not user stories) | 6 |

## RSpec tests

In [`spec/`](../spec/): services, requests, jobs and models, including the recommendation engine, calendar sync, weather, receipt parsing, shopping gaps, and authorization between users.

## Trying the live app

1. Create an account and complete onboarding.
2. **Wardrobe** — Add a top and a bottom. Generated product images arrive about 35 seconds apart, so untick **Generate a product image** for the fastest path.
3. **Calendar** — Choose **Use demo week**, then **Generate outfits**.
4. **Outfits** — Browse the week, open **Today's outfits**, and choose **I wore this**.
5. **Shop** — See suggestions for wardrobe gaps.
