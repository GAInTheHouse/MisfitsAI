# 167 — Wardrobe still says to plan a week that was just planned

Issue: [GAInTheHouse/MisfitsAI#167](https://github.com/GAInTheHouse/MisfitsAI/issues/167)

Fix plan only. No application code in this change.

## Problem

Finishing onboarding opens `/wardrobe` with the notice “Welcome to your wardrobe!” and a primary button, “Next: plan your week”. That week was already built on the previous step. Calendar has Monday–Sunday filled in, and Outfits has seven looks. The first screen after onboarding tells a new person they have not done the thing they just watched happen. Following the button lands on a week that is already set.

Expected: if the current week already has outfit recommendations, the button links to that week with wording like “See this week”. If it does not, keep “Next: plan your week”.

## Root cause

The wardrobe header decides the button only from the closet, not from the current week.

- `app/views/garments/show.html.erb:5` renders `garments/status` on `/wardrobe` (`config/routes.rb:21`, `resource :wardrobe` → `GarmentsController`).
- `app/views/garments/_status.html.erb:4` sets `ready` from `user.garments.visible.outfit_ready?`.
- `app/views/garments/_status.html.erb:11-13` renders `link_to "Next: plan your week", week_plan_path` whenever `ready` is true. There is no week lookup.
- `app/models/garment.rb:54-57` — `outfit_ready?` is true when the relation has a dress, or both a top and a bottom. It says nothing about a week plan.
- `app/controllers/onboarding/steps_controller.rb:86-91` — `handle_step_3` imports the starter wardrobe, then calls `Planner::WeekPlanner.ensure_week!`, `apply_demo_week!`, and `generate!` before `advance_to(4)`.
- `app/views/onboarding/_step_5.html.erb:10-22` shows those recommendations, then “Enter My Wardrobe”.
- `app/controllers/onboarding/steps_controller.rb:118-120` — `handle_step_5` only marks onboarding complete and redirects to `wardrobe_path` with “Welcome to your wardrobe!”. It does not plan again, and it does not need to: the week already exists.
- The same partial is replaced after create, hide, and destroy (`app/views/garments/create.turbo_stream.erb:3`, `app/views/garments/destroy.turbo_stream.erb:2`, `app/controllers/garments_controller.rb:74`, `app/services/wardrobe/set_hidden.rb:27`), so the branch has to live in the partial.

Week lookup to reuse, not reimplement:

- `app/services/planner/week.rb:7-9` — `Planner::Week.current_start(user)` is Monday in the user’s time zone. `Planner::WeekPlanner.ensure_week!` (`app/services/planner/week_planner.rb:16-18`) stores the plan under that date.
- `app/services/navigation.rb:34-38` — `Navigation.outfits_complete?(user)` is the design-doc §7.2 check: the plan for `Planner::Week.current_start(user)` has at least one `outfit_recommendation`. The stepper already calls `Navigation.build` from `app/views/shared/_stepper.html.erb:2`.
- Do not use `Navigation.calendar_complete?` (`app/services/navigation.rb:23-32`). A demo or edited calendar with no recommendations should still say “Next: plan your week”.

`week_plan_path` is a singular resource (`config/routes.rb:42`). `WeekPlansController#show` loads that same current week through `ensure_week!` (`app/controllers/week_plans_controller.rb:46-47`). The new label stays on `week_plan_path`. There is no week id to pass.

## Proposed fix

In `app/views/garments/_status.html.erb`, keep the `ready` gate and the planning hint (`unless ready`). When `ready`:

- If `Navigation.outfits_complete?(user)`, render `link_to "See this week", week_plan_path, class: "btn-primary"`.
- Otherwise keep `link_to "Next: plan your week", week_plan_path, class: "btn-primary"`.

Call `Navigation.outfits_complete?` directly. It is read-only. Do not call `Planner::WeekPlanner.ensure_week!` from the wardrobe view: that creates a plan and seven `none` events just to choose a label.

No controller, onboarding, or route change. Turbo replacements pick up the branch because they re-render this partial.

## Files

- `app/views/garments/_status.html.erb` — the only application edit.
- `spec/requests/garments_spec.rb` — cover both labels.

## Tests

`spec/requests/garments_spec.rb`, `GET /wardrobe`:

- Keep “shows the next-step link with a top and a bottom” (`spec/requests/garments_spec.rb:30-36`): closet is outfit-ready, no current-week recommendations, body includes “Next: plan your week” and does not include “See this week”.
- Add: top and bottom, plus a `week_plan` at `Planner::Week.current_start(user)` with one `outfit_recommendation`. Body includes “See this week”, the anchor href is `week_plan_path`, body does not include “Next: plan your week”, and the planning hint stays absent.
- Add: the same closet, but the recommendation’s `week_start` is `Planner::Week.current_start(user) - 7`. Body still includes “Next: plan your week” and does not include “See this week”.
- Leave the empty-closet and hidden-garment examples (`spec/requests/garments_spec.rb:12-18`, `:38-50`) as they are. `outfit_ready?` remains the outer gate.
- Re-run the query-count example (`spec/requests/garments_spec.rb:90-98`). `outfits_complete?` is one `exists?` per request, so the few-garment and many-garment counts should stay equal.

No new onboarding request example. `spec/requests/onboarding/steps_spec.rb:75-84` completes step 5 without running `handle_step_3`, so it does not reproduce this screen. The garments examples above lock the partial the issue names.

## Risks

- Both labels still go to `week_plan_path`. That page still says “Set your events for the week, then generate outfits” and still shows “Generate outfits” (`app/views/week_plans/show.html.erb:5`, `:24`). This issue only corrects the wardrobe button. Changing that page is a separate copy problem.
- `outfits_complete?` is true when the current week has any recommendation, including a single day. That matches “already has outfits” and the stepper. A current week with events and zero recommendations keeps “Next: plan your week”.
- A hand-rolled `Date.current.beginning_of_week` would disagree with `Planner::Week.current_start` near a Monday boundary in the user’s time zone. Reuse the helper.
- Creating the week from the view with `ensure_week!` would write rows on a GET. The check must stay read-only.
- Hiding the last top or bottom still drops `ready`, so neither button shows, even if an older week has recommendations.

## Out of scope

- Moving `apply_demo_week!` or `generate!` off `handle_step_3`, or changing “Enter My Wardrobe”.
- Week-plan page copy, the Generate outfits button, and the stepper.
- Linking to `outfits_path` or `today_outfits_path`. The week page already links to today’s outfits when recommendations exist (`app/views/week_plans/show.html.erb:25-27`).
- Removing the button when a week exists. The issue asks for a link to that week.
- Browsing any week other than the current one. The route is singular and always loads `Planner::Week.current_start`.
