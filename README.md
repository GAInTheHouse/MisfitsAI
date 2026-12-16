# misfitAI

Personal wardrobe planner: digitize your closet, sync your week, and get outfits matched to your events, the weather and what is clean.

- **Live app:** https://misfits-ai-demo-5e25da632c7b.herokuapp.com/
- **Final submission details:** [submissions/final.md](submissions/final.md)

## Team

| Name | UNI |
|------|-----|
| Gautam Agarwal | ga2726 |
| Markos Bontozoglou | mb5644 |
| Taha Lahlou | tl3386 |
| Ashton Lollis | adl2199 |

## Run locally

Prerequisites: Ruby 3.3.14, Bundler, PostgreSQL 16, libvips, and Google Chrome (for the browser-based Cucumber scenarios).

```bash
createdb misfit_development misfit_test
bundle install
cp .env.example .env
bin/rails db:migrate db:seed
bin/dev
```

Open http://localhost:3000. Sign up, or use the seeded local account `demo@misfit.ai` / `changeme`. The default `AI_ADAPTER=fake` needs no API keys.

## Test

```bash
RAILS_ENV=test bin/rails db:prepare tailwindcss:build
AI_ADAPTER=fake bundle exec rspec
AI_ADAPTER=fake bundle exec cucumber
```

Prefix either suite with `COVERAGE=true` to measure coverage.

## AI smoke (real GCP, billed)

```bash
AI_ADAPTER=vertex bin/rails runner bin/ai_smoke
```

## More documentation

- [Runbook](docs/runbook.md)
- [Google Cloud setup](docs/google-cloud-setup.md)
