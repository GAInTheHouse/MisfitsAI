# UX 135: Today's outfits navigation

Issue: [GAInTheHouse/MisfitsAI#135](https://github.com/GAInTheHouse/MisfitsAI/issues/135)

Viewport called out in the issue: 1280px on `/outfits/today`. Do not change product code in this commit. This file is the fix plan only.

## Problem

Today's outfits is the laundry loop ("I wore this"), and it is hard to find and hard to use.

- Outfits (`/outfits`) has no link to today. The only entry is Week Plan, and only after the week has recommendations.
- On Monday the day control is a single "Tuesday →" button. It sits on its own row, shoved to the right, away from the date "Monday, December 14". There is no previous control, so yesterday (Sunday) is unreachable.
- A black dot sits in the left margin of a one-outfit day. The timeline rule beside it does not read as a line.
- Garment captions are locked to the 64px thumbnail. "Striped T Shirt" wraps after "T", so "Shirt" is alone on the second line.
- "Back to calendar" goes to Week Plan. The header still highlights Outfits, because the path is `/outfits/today`.

## Root cause

**No link from Outfits.** `app/views/outfits/index.html.erb` header actions are only "← Calendar" (`week_plan_path`) and "Regenerate week". `app/views/week_plans/show.html.erb` (lines 25–27) is the only "Today's outfits" link, and it renders only when `@week_plan.outfit_recommendations.exists?`.

**Lone next-day control.** Weeks start Monday (`app/services/planner/week.rb`, `beginning_of_week(:monday)`). `TodayOutfitsController#show` sets `@previous_date` / `@next_date` only when that date falls inside `week_start..week_start+6`. On Monday, `@previous_date` is nil. `app/views/today_outfits/show.html.erb` prints the date in its own paragraph (line 11), then a separate `nav` with `justify-between` (lines 13–24). The missing previous day is an empty `<span>`, so the only link ("Tuesday →") is pushed to the far edge. `selected_date` drops any date outside the current week and falls back to today, so a Sunday link would bounce back to Monday if one were added without a controller change. `spec/requests/planner/today_outfits_spec.rb` locks the Monday case to exactly `["Tuesday →"]` (the example date `2026-10-19` is a Monday).

**Stray timeline dot.** For every non-empty day, `show.html.erb` (lines 35–39) wraps segments in `<ol class="relative border-l border-[var(--line)]">`. `app/views/today_outfits/_segment.html.erb` (lines 4–6) always paints a 12px ink dot (`background: var(--ink)`, `#111`) positioned against that `ol` (`li` is not `relative`). The rule uses `--line` (`#d9d9d4`) on the page background `--bg` (`#f2f2f0`) from `app/assets/tailwind/application.css`. On a single outfit the faint rule disappears and the dot reads as an orphan bullet. The same partial is re-rendered by `OutfitWearsController#update` and `Planner::ExplainOutfitJob#broadcast_card`, so a marker flag has to survive those replaces.

**Stranded "Shirt".** `_segment.html.erb` line 33 sets the caption column to `w-16` (64px) with `text-center`. The name (line 37) is `text-[11px] leading-tight line-clamp-2`. `line-clamp-2` allows two lines but the browser fills line 1 greedily, so "Striped T" stays up and "Shirt" drops. This caption exists only on the today segment. `app/views/outfits/_garment_collage.html.erb` uses the same 64px thumb and does not print the name under it.

**Back link vs header.** `show.html.erb` line 9 links "Back to calendar" to `week_plan_path`. `ApplicationController#current_nav` (`app/controllers/application_controller.rb` lines 14–19) treats every path starting with `/outfits` as `:outfits`, so `nav_link_class` underlines Outfits on this page. The highlight matches the URL. The back link does not.

## Proposed change

Keep `/outfits/today` under Outfits. Do not retarget `current_nav` to Calendar.

1. **Entry points.** In `app/views/outfits/index.html.erb`, add `link_to "Today's outfits", today_outfits_path` in the header action row, using the same label as Week Plan. Leave the existing Week Plan link in place. Show the Outfits link even when the week is empty; the today page already says "Plan your week first."

2. **One date control.** In `show.html.erb`, put previous, the formatted date, and next in a single group (prev · date · next), not a date paragraph plus a `justify-between` nav. Always render both sides inside the current Monday–Sunday week. On Monday, previous is "← Sunday" and it loads that date instead of hiding the control.

3. **Sunday only, not a history browser.** Teach `TodayOutfitsController#show` to resolve the week plan for the selected date (`beginning_of_week(:monday)`), not only `WeekPlanner.ensure_week!` for the current week. Allow the current week, plus the previous week's Sunday when the selected day is that Sunday or the current Monday. From that Sunday, next returns to Monday and previous is omitted, so the control cannot walk into older weeks. A Sunday with no plan uses the existing empty state for that date. Do not fall back to today for this one out-of-week date.

4. **Timeline chrome only when it connects something.** When `@outfits.size > 1`, keep the rail and dots, and darken the rail to `--line-strong` so the line is visible. When there is one outfit, render the card with no `border-l` and no dot. Keep the `timeline-segment` class so existing feature steps that count segments still pass. Pass an explicit marker local into `today_outfits/segment` from the show view, from `OutfitWearsController`, and from `ExplainOutfitJob`. Do not add `relative` to the `li` without retuning `-left-[7px]`; the dot is positioned against the `ol`.

5. **Captions.** In `_segment.html.erb`, keep the thumbnail at `w-16 h-16`. Widen the column around it (about `w-24`) and set `text-balance` (Tailwind v4) on the name so "Striped T Shirt" splits as "Striped" / "T Shirt" instead of stranding "Shirt". Keep `line-clamp-2`.

6. **Back link.** Change "Back to calendar" to "Back to outfits" and point it at `outfits_path`. Leave the empty-state "Go to Calendar" link (`week_plan_path`) as the way to plan a week.

## Files to touch

- `app/views/outfits/index.html.erb` — Today's outfits link.
- `app/views/today_outfits/show.html.erb` — date control, back link, conditional rail.
- `app/views/today_outfits/_segment.html.erb` — conditional dot, wider caption.
- `app/controllers/today_outfits_controller.rb` — Monday → previous Sunday, without opening the rest of that week.
- `app/controllers/outfit_wears_controller.rb` — pass the marker local on turbo replace.
- `app/jobs/planner/explain_outfit_job.rb` — same local on the timeline broadcast.
- `spec/requests/planner/today_outfits_spec.rb` — Monday neighbors, Sunday boundary, single-outfit markup, Outfits back link.
- `spec/requests/planner/outfits_tabs_spec.rb` (or a small request example on the outfits index) — the new link is present.

No route change. `config/routes.rb` already declares `today_outfits` before `resources :outfits`.

## Risks

- Sunday support can turn into a week pager if previous stays enabled on that Sunday. The plan stops there on purpose.
- `selected_date` currently treats every out-of-week date as today. The Sunday exception must not accept arbitrary dates.
- Turbo and the explain-outfit broadcast replace the segment, not the `<ol>`. Forgetting the marker local brings the dot back after "I wore this" or after an explanation lands.
- `text-balance` is a short-text hint. A wider column is the part that actually fits "T Shirt". Very long single tokens can still overflow; `line-clamp-2` caps height but does not add a hyphen.
- Darkening the multi-outfit rail is a small visual change beyond the single-dot bug. Skip it if the faint `--line` rule is considered intentional.
- Feature specs count `.timeline-segment`. Removing that class, or the `<li>`, breaks `features/planner/full_day_plan.feature` ("I should see 1 outfit on the timeline").
- The Monday neighbor assertion in `today_outfits_spec.rb` will fail until it expects both "← Sunday" and "Tuesday →".

## Test plan

- Outfits index, with and without generated outfits: "Today's outfits" is in the header and opens `/outfits/today`. Week Plan still shows its link after generation.
- Monday of the current week at 1280px: previous, "Monday, December 14", and next sit on one row. Previous opens Sunday of the previous week. Next opens Tuesday. Sunday does not offer a day before it. A date like `2026-11-30` still falls back to today.
- One outfit: no dot, no left rule, "I wore this" still replaces the card and does not bring the dot back. Two outfits: rail plus a dot on each segment, including after wear and after the explanation broadcast.
- Caption "Striped T Shirt" uses two lines without a line that is only "Shirt". A short name stays on one line. "In laundry" still sits under the name.
- Header highlights Outfits. "Back to outfits" returns to `/outfits`. The empty state still offers "Go to Calendar".
- Request specs above, plus `features/planner/full_day_plan.feature` (one outfit and two outfits on the timeline). Check the today page at 1280px and at a phone width so the date row does not overflow.
