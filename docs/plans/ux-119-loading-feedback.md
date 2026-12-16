# UX #119 — Loading feedback for Search and Generate outfits

Issue: [GAInTheHouse/MisfitsAI#119](https://github.com/GAInTheHouse/MisfitsAI/issues/119). Search (~5s) and Generate outfits (~7s) leave the button label unchanged while the control is disabled. Generate’s only extra cue is Turbo’s default progress bar.

## Problem

On Wardrobe → Describe item → Search, submitting “white oxford shirt” disables the Search control but the caption stays “Search”. The results frame under the form stays empty until the response replaces it (about 5.2s, HTTP 200).

On Week Plan, “Generate outfits” stays labeled “Generate outfits” while disabled. After about 7.2s the app navigates to Outfits. A hairline blue bar at the top of the window is easy to miss.

A multi-second wait with an unchanged label feels like a dead click. People press again or leave.

Expected: the button says “Searching…” or “Generating your week…”, and a spinner plus status sits where the results will appear, until those results or the Outfits page are on screen.

## Root cause

A search of the tree finds no `data-disable-with`, `disable_with`, `data-turbo-submits-with`, or `.turbo-progress-bar` in app views, CSS, or JavaScript. The behavior comes from Rails defaults plus Turbo, and the two buttons are not the same kind of control.

### Search stays “Search”

`app/views/wardrobe/searches/_form.html.erb` renders `f.submit "Search"`. `form_with`’s submit helper calls `submit_tag`, which calls `set_default_disable_with` (`actionview` 8.1.4.1, `ActionView::Helpers::FormTagHelper`). `config/application.rb` uses `config.load_defaults 8.0` and nothing in `config/` turns off `automatically_disable_submit_button`, so the input is rendered with `data-disable-with` set to the same string as its value: `"Search"`.

Turbo does not read `data-disable-with`. That attribute belonged to rails-ujs. This app’s `app/javascript/application.js` only imports `@hotwired/turbo-rails` and Stimulus (`config/importmap.rb` pins `turbo.min.js`; `Gemfile.lock` has `turbo-rails` 2.0.23, which bundles `@hotwired/turbo` ^8.0.23). Turbo always sets `disabled` on the submitter for the request, and it changes the caption only when `data-turbo-submits-with` is present (Turbo PR hotwired/turbo#869). That attribute is not set, so the disabled input still reads Search. Changing `data-disable-with` to “Searching…” would not change the visible label either, because nothing in this stack consumes it. Even a consumer would see no change today, because Rails copies the idle label into the attribute.

The form posts into a frame:

```erb
form_with ..., data: { turbo_frame: "garment_search_results" }
```

`Wardrobe::SearchesController#create` (`app/controllers/wardrobe/searches_controller.rb`) renders `app/views/wardrobe/searches/create.html.erb`, which fills `turbo-frame#garment_search_results`. Frame requests do not start Turbo’s progress bar. They set `busy` and `aria-busy="true"` on the frame until the response replaces its contents.

The frame is empty at every call site, and no CSS reacts to `[busy]`:

- `app/views/garments/_add_panel.html.erb` (Describe item → Search)
- `app/views/onboarding/_step_2.html.erb`
- `app/views/wardrobe/searches/new.html.erb`

Photo AI and Receipt use `shared/spinner` as the body of a lazy `turbo_frame_tag` (`loading: :lazy`). That placeholder is for the frame’s initial `src` fetch, not for a form submit, and Search does not use it.

`.btn-primary` in `app/assets/tailwind/application.css` sets its own background and color and has no `:disabled` rule, so the disabled control also keeps the same colors.

### Generate outfits stays “Generate outfits”

`app/views/week_plans/show.html.erb` uses `button_to "Generate outfits", generate_week_plan_path`. With `load_defaults 8.0`, `button_to_generates_button_tag` is true, so Rails 8.1 builds a `<button>` via `content_tag` (`ActionView::Helpers::UrlHelper#button_to`). That path does not call `set_default_disable_with`. The Generate button has no `data-disable-with` and no `data-turbo-submits-with`. Turbo still disables the submitter and leaves the text alone.

`WeekPlansController#generate` (`app/controllers/week_plans_controller.rb`) runs `Planner::WeekPlanner.generate!` in the request, then `redirect_to outfits_path`. There is no `data-turbo-frame`, so this is a Turbo Drive visit. Drive is the only path that shows the progress bar. Turbo injects `.turbo-progress-bar` itself (fixed, top, 3px, `#0076ff`, shown after a 500ms delay). Nothing in `app/assets/tailwind/application.css` or the layout restyles it. The app accent is near-black (`--accent: #1b1b19`), so the blue hairline is Turbo’s default bar, not an app element. A 3px bar at the top of the window is the only in-flight cue, and it does not say what is happening.

The not-enough-garments branch renders `:show` with status 422 and does not redirect. Any loading label has to clear when that response replaces the page.

## Proposed change

Use `data-turbo-submits-with` for the caption. Leave Rails’ `data-disable-with` alone; do not treat it as the switch that updates the label. Keep the idle labels “Search” and “Generate outfits” so existing `click_button` steps still match the resting markup. Reuse `app/views/shared/_spinner.html.erb` (`role="status"`, `aria-live="polite"`). Do not move generation or search into a job, and do not turn Generate into a frame: success is a redirect to Outfits.

### Search

In `app/views/wardrobe/searches/_form.html.erb`:

```erb
<%= f.submit "Search", class: "btn-primary", data: { turbo_submits_with: "Searching…" } %>
```

`f.submit` is an `<input type="submit">`. Turbo writes `data-turbo-submits-with` into `value` after it has already built `FormData`, so `params[:commit]` stays `"Search"`. `SearchesController` does not read `commit`.

Do not put the status inside `turbo-frame#garment_search_results`. The create response replaces the frame’s children, so a placeholder that lived there would exist only for the first search. On the next search the frame would be `[busy]` with no status node, and the previous results would sit there unlabeled.

Add `app/views/wardrobe/searches/_results_frame.html.erb` and render it in place of the empty `turbo_frame_tag` in the three call sites above:

```erb
<div class="search-results-slot space-y-3">
  <div class="search-pending">
    <%= render "shared/spinner", message: "Searching…" %>
  </div>
  <%= turbo_frame_tag "garment_search_results" %>
</div>
```

In `app/assets/tailwind/application.css`, next to `.spinner`:

```css
.search-results-slot .search-pending {
  display: none;
}
.search-results-slot:has(turbo-frame[busy]) .search-pending {
  display: flex;
}
.search-results-slot:has(turbo-frame[busy]) turbo-frame {
  display: none;
}
```

`[busy]` is set for the whole frame request, including a second search and an error render (`render :create` with `@error`). Hiding the frame while it is busy keeps stale results from looking like the answer. When the response lands, Turbo clears `busy` and the new frame contents (results, empty copy, or `role="alert"`) show. The stylesheet already uses `:has()` for pills and `.selection-card`.

Do not use the HTML `hidden` attribute or Tailwind’s `hidden` class for this toggle. Tailwind v4 preflight sets `[hidden] { display: none !important }`, which this rule could not override.

### Generate outfits

In `app/views/week_plans/show.html.erb`, wrap the existing button and a sibling status. The status has to be outside the `<button>`: Turbo replaces a button’s text with `data-turbo-submits-with` and would wipe a spinner placed inside it.

```erb
<div class="generate-outfits inline-flex items-center gap-3">
  <%= button_to "Generate outfits", generate_week_plan_path, method: :post,
        class: "btn-primary px-4 py-2",
        data: { turbo_submits_with: "Generating your week…" } %>
  <div class="generate-outfits-status">
    <%= render "shared/spinner", message: "Generating your week…" %>
  </div>
</div>
```

```css
.generate-outfits-status {
  display: none;
}
.generate-outfits:has(button:disabled) .generate-outfits-status {
  display: flex;
}
```

Turbo sets `disabled` on the submitter at request start and removes it when the visit finishes (the redirect response, or the 422 re-render of the week plan). The status tracks that attribute, so it stays up until Outfits replaces the document, and it does not stick after the wardrobe-guard alert.

Leave the default progress bar in place. It can stay as a secondary cue. Do not restyle `.turbo-progress-bar` as the fix; the issue is that the bar is easy to miss and does not name the action.

Out of scope: `button_to "Regenerate week"` on `app/views/outfits/index.html.erb` has the same gap. This issue is Search and Generate outfits only.

## Files to touch

- `app/views/wardrobe/searches/_form.html.erb` — `data-turbo-submits-with="Searching…"` on the submit input.
- `app/views/wardrobe/searches/_results_frame.html.erb` — new partial: status outside the frame.
- `app/views/garments/_add_panel.html.erb` — render the partial instead of an empty frame.
- `app/views/onboarding/_step_2.html.erb` — same.
- `app/views/wardrobe/searches/new.html.erb` — same.
- `app/views/week_plans/show.html.erb` — `data-turbo-submits-with="Generating your week…"` and the sibling status.
- `app/assets/tailwind/application.css` — show each status only while the frame is `[busy]` or the generate button is `:disabled`.
- `spec/requests/wardrobe/searches_spec.rb` — assert the attribute and the pending region on the wardrobe page and `GET /wardrobe/searches/new`.
- A week-plan request spec (none covers the button today) — assert `data-turbo-submits-with="Generating your week…"` and `.generate-outfits-status` on `GET /week_plan`.
- One `@javascript` Cucumber scenario for each flow, if a delayed stub is practical (see test plan). Rack test never runs Turbo, so it cannot prove the caption changes.

No controller, route, or service changes.

## Risks

- Implementing this with `data: { disable_with: "Searching…" }` only updates an attribute Turbo ignores. The label will not change. The attribute that works is `data-turbo-submits-with`.
- A status node inside the results frame vanishes on the first successful response. The second search then has no place to show “Searching…”.
- Hiding `turbo-frame` while `[busy]` is required so old results do not remain the only content. The status has to be a sibling, not a child of the frame, or that rule hides it too.
- Each page must render `_results_frame` once. A second `id="garment_search_results"` on the same document would make the form target the wrong frame.
- `button_to` already emits a `<form class="button_to">`. The wrapper `div.generate-outfits` should be the flex item inside the existing `flex flex-wrap gap-3` row so the spinner sits next to that button and not on its own row.
- The 422 guard (`flash.now` alert plus the wardrobe link) must re-enable the button and hide the status. Do not disable the button in the server render.
- Resting accessible names must stay “Search” and “Generate outfits”. `features/support/wardrobe_helpers.rb` calls `click_button "Search"`, and `features/step_definitions/week_plan_steps.rb` calls `click_button "Generate outfits"`. Those scenarios use rack test unless tagged `@javascript`.
- On a `<button>`, Turbo assigns the submits-with string to the button’s text and would remove a nested spinner. Keep the spinner outside.
- `.btn-primary` still has no disabled styling. The new label and the spinner are the visible change; a follow-up can add opacity later without being required for this issue.
- `Regenerate week` will still look idle. That is intentional for this issue.

## Test plan

Request specs (no browser; they lock the markup the client behavior depends on):

- `GET /wardrobe` and `GET /wardrobe/searches/new` include `data-turbo-submits-with="Searching…"`, one `turbo-frame#garment_search_results`, and `.search-pending` as a sibling of that frame (not inside it). The submit `value` is still `Search`.
- `POST /wardrobe/searches` still renders results, the empty-state copy, and the provider error inside the frame, and does not include `.search-pending` in that response. Existing examples in `spec/requests/wardrobe/searches_spec.rb` cover the results and the error text.
- `GET /week_plan` includes `data-turbo-submits-with="Generating your week…"` and `.generate-outfits-status`. The button text is still `Generate outfits`. There is no `data-turbo-submits-with` requirement on Sync again, Use demo week, or Connect Google Calendar.

Cucumber, rack test (existing scenarios, should stay green without step edits):

- `features/wardrobe/search.feature` still finds the Search button and the result cards.
- `features/planner/week_plan.feature` “Demo week and generate outfits” still reaches “Your Outfits”.
- “Generate is blocked without enough garments” still shows “Add at least one top and one bottom” and the wardrobe link, with the button reading “Generate outfits” after the 422 render.

Cucumber, `@javascript` (Cuprite, already registered in `features/support/env.rb` and selected by `features/support/hooks.rb`). Rack test submits synchronously and never applies `data-turbo-submits-with` or `[busy]`.

- Search: stub the image-search HTTP call to pause, submit from Describe item → Search, and while it is paused assert the submit value is “Searching…”, `#garment_search_results` is `[busy]`, and “Searching…” is visible in `.search-pending`. After the stub returns, the status is gone and the result cards are visible. Repeat the search once so the status is not only the first-response placeholder.
- Generate: with a wardrobe that can generate, pause `Planner::WeekPlanner.generate!` (or the work it calls), click Generate outfits, and while it is paused assert the button text is “Generating your week…” and `.generate-outfits-status` is visible. When it finishes, the Outfits page is shown and the status is gone.
- Guard: generate with an empty wardrobe and assert the alert is shown, the button is enabled, and its text is “Generate outfits”.

Manual check at 1280px, matching the issue:

- Wardrobe, Describe item → Search, “white oxford shirt”. The button reads Searching…, the spinner is in the results slot, and both stay until the results (or an error) replace them. The top progress bar is absent for this frame request.
- Week Plan, Generate outfits. The button reads Generating your week…, the spinner is beside it, and both stay until Outfits is on screen. The blue progress bar may still appear; it is not the only cue.
