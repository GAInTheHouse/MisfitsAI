# UX 131 — Name each Week Plan day, and keep the row on screen while saving

GitHub: [GAInTheHouse/MisfitsAI#131](https://github.com/GAInTheHouse/MisfitsAI/issues/131)

## Problem

Week Plan (`/week_plan`) renders seven day cards. Each card is its own radio group (Work meeting, Date night, Gym, Casual, No major event), but the weekday is only nearby text. A screen reader hears seven identical "Work meeting" choices and cannot tell Monday from Tuesday.

Choosing a different event saves, and the selected pill does turn solid. For a moment the card itself is gone: a tall blank gap sits in its place (Wednesday stays below the hole), then the card fades back with the new choice. There is no separate "Saved" message. The filled pill is the confirmation, and it should stay visible.

## Root cause

### The radios are not named by day

`app/views/week_plans/_day_row.html.erb` prints the weekday and date in a plain `div` (lines 7–9), then a `form_with` whose radios are labeled only by the event copy (lines 22–32). There is no `fieldset` or `legend`. The accessible name of each input is the wrapping label's text (`Work meeting`, `Date night`, and so on from `config/options.yml`).

`form_with model: event` scopes params as `week_event[event_type]`. Rails then ids every radio `week_event_event_type_<value>` (`ActionView` `field_id` plus the radio value suffix). The record id is not part of that id, so the same five ids are repeated on all seven days. The forms are separate, so the browser still treats each card as its own group, but duplicate ids are invalid. Turbo's stream focus restore uses `document.getElementById` (`withPreservedFocus` in turbo-rails 2.0.23), which returns the first match. After a save, focus can land on Monday's copy of the radio that was just used.

`app/views/week_plans/_week_plan.html.erb` renders one `_day_row` per `week_events` row inside the `week_plan` frame. Nothing in that loop adds a group name.

### Saving replaces the card with an invisible one

`WeekEventsController#update` (`app/controllers/week_events_controller.rb`, lines 13–18) answers the auto-submitted PATCH with `turbo_stream.replace` of `dom_id(@event)`, rendering `_day_row` again. The partial's root is that same `<turbo-frame>` (`_day_row.html.erb` line 4).

The card inside always carries:

```erb
animation: weekRowIn 0.35s ease both; animation-delay: <%= event.date.wday * 40 %>ms
```

`@keyframes weekRowIn` in `app/views/week_plans/show.html.erb` (lines 34–37) starts at `opacity: 0`. `animation-fill-mode: both` applies that `from` keyframe during the delay. Tuesday (`wday` 2) is invisible for 80ms, then fades in over 350ms. The element still takes its layout height, so the next day sits under a tall blank gap. The pill had already updated: `shared--pill-group` checks the input and dispatches `change` (`app/javascript/controllers/shared/pill_group_controller.js`), `shared--auto-submit` submits (`app/javascript/controllers/shared/auto_submit_controller.js`), and `.pill:has(input:checked)` fills the pill (`app/assets/tailwind/application.css`). The stream throws that node away and plays the entrance animation again.

The replace is a full `replaceWith`, not a morph. turbo-rails 2.0.23 supports `method: :morph` on `turbo_stream.replace`; this action does not pass it.

The same partial is also what calendar sync swaps in. `Planner::CalendarSync#broadcast_week_plan!` (`app/services/planner/calendar_sync.rb`, lines 148–154) replaces target `week_plan` with `_week_plan`, which renders every day row with `weekRowIn`. That replay is the same animation, on a different stream.

The row still has to be refreshed after a manual save: `update` sets `source: "manual"` and `calendar_events.delete_all`, and the left column lists those synced events. The refresh should not hide the card.

## Proposed change

1. In `_day_row.html.erb`, wrap the pills in a `fieldset` with a `legend` whose text is the weekday and date, for example `Tuesday, Dec 15` via `strftime("%A, %b %-d")`. Put that text in a `span` with `sr-only` inside the legend (Tailwind's `sr-only` is already used on these inputs). Reset the fieldset so it does not gain the user-agent border, padding, or `min-inline-size: min-content`: `border-0 p-0 m-0 min-w-0`. Leave the visible weekday and date block as it is. Do not also set `aria-label` on the radios; the legend names the group, and a second name would be announced with it. Screen readers should then hear the day with the choice ("Tuesday, Dec 15" plus "Date night").

2. Pass `namespace: dom_id(event)` to that `form_with`. Rails prefixes ids (`week_event_42_week_event_event_type_date_night`) and does not change the param name `week_event[event_type]`, so `WeekEventsController#event_params` stays valid. Each day's five ids become unique, and focus restore can find the radio that was used.

3. Play `weekRowIn` only on the first paint of the page. Add an `animate` local, default `false`. `app/views/week_plans/show.html.erb` passes `animate: true` into `_week_plan`, and `_week_plan` forwards it to each `_day_row`. The update action and `broadcast_week_plan!` omit it, so a save or a sync does not restart `opacity: 0`.

4. In `WeekEventsController#update`, keep rendering `_day_row` (the synced-event list has to disappear), but call `turbo_stream.replace(..., method: :morph)` and do not pass `animate`. Morph updates the frame in place; the selected pill stays the confirmation. Unique ids from step 2 are required first: Idiomorph and `withPreservedFocus` both match on id.

No new "Saved" string. The filled pill remains the only confirmation.

## Files to touch

- `app/views/week_plans/_day_row.html.erb` — fieldset, legend, `namespace:`, `animate` local
- `app/views/week_plans/_week_plan.html.erb` — forward `animate`
- `app/views/week_plans/show.html.erb` — pass `animate: true` on the initial render; keep `@keyframes weekRowIn`
- `app/controllers/week_events_controller.rb` — `method: :morph`, no entrance animation
- `spec/requests/planner/calendar_connect_spec.rb` or a new `spec/requests/planner/week_event_day_row_spec.rb` — HTML and turbo-stream assertions
- `features/planner/week_plan.feature` — legend present, and the existing pill-save scenario still passes

`app/services/planner/calendar_sync.rb` needs no edit if `_week_plan` defaults `animate` to false. Do not change pill Stimulus, event-type options, or the PATCH params.

## Risks

- A `fieldset` without the border, padding, and `min-inline-size` reset will shift the row. `position` and clipping on the `legend` element itself are unreliable; the visually hidden class belongs on an inner `span`.
- Browse mode can read the visible "Tuesday" / "Dec 15" and then the legend "Tuesday, Dec 15" when the group is entered. That is the group name the issue asks for. Do not add a second `aria-label` on each radio.
- Morphing while ids are still duplicated can pair Tuesday's radio with Monday's. Ship the `namespace` change in the same change as `method: :morph`.
- Morph leaves Stimulus controllers connected when the element is preserved. `shared--auto-submit` and `shared--pill-group` stay on the same nodes; confirm a second click on that day still PATCHes.
- `calendar_events.delete_all` must still show up in the morphed left column. A day that listed several synced events should lose that list after a manual pick, without the card disappearing.
- `broadcast_replace_to` of the whole `week_plan` frame still replaces that outer frame. Defaulting `animate` to false stops every day from fading out on sync. The outer frame swap can still be a brief redraw; this issue's gap is the per-day `weekRowIn` replay.

## Test plan

- Request: `GET /week_plan` as an onboarded user. With Nokogiri, each `.week-plan-row` has one `fieldset` whose `legend` text includes that row's weekday and date (`Monday` through `Sunday`). There are 35 radios and 35 distinct `id`s. Each radio sits inside its day's fieldset. The visible weekday text is unchanged.
- Request: `PATCH` one event as `turbo_stream` with a new `event_type`. The body includes `action="replace"` and `method="morph"`, includes the legend, and does not include `weekRowIn`. The event is persisted, `week_plan.source` is `manual`, and that day's `calendar_events` are gone. An HTML PATCH still redirects to `week_plan_path`.
- Request or model-level: a day with two timed `calendar_events` renders their summaries on `GET`, and the turbo-stream body after PATCH no longer includes those summaries.
- Cucumber: `features/planner/week_plan.feature` "Clicking a pill saves that day" still passes (`@javascript`). Add an assertion that the legend text is in the page (`visible: :all`, because it is `sr-only`).
- Manual, 1280px, on `/week_plan`: VoiceOver or the accessibility tree announces Tuesday's "Date night" with Tuesday (and the date), not as a bare "Date night" among seven identical groups. Click Tuesday → Date night. The Tuesday card stays put (no blank gap, Wednesday does not sit under a hole), the Date night pill stays filled, and focus remains on that day's control. Arrow between the five choices and confirm the group does not jump to Monday. Sync or "Use demo week" still shows seven days and does not fade the list out.
