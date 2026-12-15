# 170 — “Expand” stays on the closet panel after it is open

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/170

## Problem

Onboarding step 3 of 6 (“What’s already in your closet?”) has an “Add your own items” disclosure. The summary always ends with the word Expand, including while the Search, Manual, Photo, and Receipt tabs are visible. The next click collapses the panel, so the control describes the opposite action.

The stored step index is 0-based. `onboarding_step == 2` renders `app/views/onboarding/_step_2.html.erb`, and `app/views/onboarding/show.html.erb` line 12 prints that as “Step <%= @step + 1 %> of 6”.

The summary’s accessible name is the text of its rendered contents. Today that name stays “+ Add your own items (Search, Manual, Photo, or Receipt) Expand” after the panel opens.

## Root cause

The right-hand word is a static span. The `<details>` element never gets the `group` class, so the `group-open:` variant used on the measurements disclosure cannot apply here.

- `app/views/onboarding/_step_2.html.erb:26` — `<details>` has layout classes only. It renders the `open` attribute when `params[:intake]` is present, and it still has no `group` class.
- `app/views/onboarding/_step_2.html.erb:27-29` — the summary is a flex row. The left span is “+ Add your own items (Search, Manual, Photo, or Receipt)”. The right span (`text-xs font-normal text-[var(--muted)]`) is the literal “Expand”.

The measurements disclosure on step 1 of 6 already swaps its whole label:

- `app/views/onboarding/_step_0.html.erb:33` — `<details class="group">`. Tailwind’s `group-open` variant matches a `.group` ancestor that is `[open]` (the `<details>` element).
- `app/views/onboarding/_step_0.html.erb:35` — closed label: `group-open:hidden` (“+ Add measurements (optional)”).
- `app/views/onboarding/_step_0.html.erb:36` — open label: `hidden group-open:inline` (“− Hide measurements”).

`hidden` and `group-open:hidden` are `display: none`. Browsers omit those nodes from the accessibility tree, so only the visible span is in the summary’s accessible name. Closed, step 0’s name is “+ Add measurements (optional)”. Open, it is “− Hide measurements”.

`app/assets/tailwind/application.css:1` imports Tailwind v4 (`@import "tailwindcss"`). `group-open` is built in. No new CSS is required. Nothing else in the repo uses this variant.

## Proposed fix

Keep the left-hand label. Swap only the right-hand word, using the same two-span pattern as `_step_0.html.erb`. Add `group` to the existing `<details>` on `_step_2.html.erb:26`. Leave `list-none`, the flex summary, the `open` attribute, and the muted type styles.

```erb
<details class="group w-full mb-8 rounded-xl border border-[var(--line)] bg-[var(--panel-strong)] p-4" <%= "open" if params[:intake].present? %>>
  <summary class="cursor-pointer text-sm font-semibold flex items-center justify-between list-none">
    <span>+ Add your own items (Search, Manual, Photo, or Receipt)</span>
    <span class="text-xs font-normal text-[var(--muted)] group-open:hidden">Expand</span>
    <span class="hidden group-open:inline text-xs font-normal text-[var(--muted)]">Collapse</span>
  </summary>
```

`group` has to sit on `<details>`, the element that receives `open`. A `group` class on `<summary>` never matches, because the summary itself is not open.

Accessible name, from the spans that are not `display: none`:

- Closed (no `open` attribute): “+ Add your own items (Search, Manual, Photo, or Receipt) Expand”. The Collapse span has `hidden` and is excluded.
- Open, including the first paint when `params[:intake]` is present and the tag is server-rendered with `open`: “+ Add your own items (Search, Manual, Photo, or Receipt) Collapse”. `group-open:hidden` removes Expand. `group-open:inline` shows Collapse, overriding `hidden` the same way line 36 of `_step_0.html.erb` already does.

The native summary already exposes expanded state. Do not add `aria-label` (it would replace the contents and freeze one name) or a second `aria-expanded`.

`justify-between` still pins the visible word to the right. The unused span is `display: none`, so it is not a flex item. `group-open:inline` inside this flex summary is blockified as a flex item, which is the same situation as the flex summary on `_step_0.html.erb:34`.

## Files

- `app/views/onboarding/_step_2.html.erb` — add `group` on the `<details>` at line 26, and replace the Expand span at line 29 with the two spans above.
- `spec/requests/onboarding/steps_spec.rb` — markup regression for both strings and the `group` / `group-open` classes.
- `features/onboarding/onboarding.feature` — one `@javascript` scenario for the visible word after open and close. Reuse `When I expand {string}` in `features/step_definitions/onboarding_steps.rb:59-61`. Add a small step only if the visible-text assertions need one.

No controller, no Stimulus controller, no CSS file.

## Tests

`spec/requests/onboarding/steps_spec.rb:95` already expects “Add your own items” on step 2. Both words will remain in the HTML, so a request spec cannot tell which word is shown. Use it to lock the markup, and use Cuprite for the swap.

Request, `onboarding_step` set to `2`, `GET /onboarding`:

- Body includes `Add your own items`.
- The disclosure `<details>` includes class `group` and does not include the `open` attribute.
- Body includes `group-open:hidden` with the text Expand.
- Body includes `hidden group-open:inline` with the text Collapse.

Request, same step, `GET /onboarding?intake=1`:

- That `<details>` includes the `open` attribute, so the open label is the one CSS shows before any click.

Cucumber, `@javascript` (Cuprite applies Tailwind; rack-test does not), on step 2 of onboarding:

- Before the click, the summary’s visible text includes Expand and does not include Collapse.
- After `I expand "Add your own items"`, visible text includes Collapse and does not include Expand.
- Click the same summary again. Visible text includes Expand and does not include Collapse.

That visible text is the accessible name. The name is the summary’s rendered contents, and `display: none` nodes are omitted from the accessibility tree. There is no `aria-label` to override it.

`features/onboarding/onboarding.feature:62-65` already expands this summary under `@javascript`. The step finds `summary` by “Add your own items”, which stays on the always-visible left span, so that scenario should keep passing. Capybara ignores hidden text by default.

## Risks

The open span must use `hidden group-open:inline`, copied from `_step_0.html.erb:36`. `invisible` (`visibility: hidden`) and `sr-only` can leave the unused word in the accessible name. That would keep the bug for assistive tech while hiding it visually.

An `aria-label` on the summary would ignore both spans. The CSS swap would change the pixels and leave the announced name stuck.

`group` on `<summary>` or on a wrapper that is not the `<details>` element will not track `open`. The server-rendered `open` from `params[:intake]` only shows Collapse when `group` is on that same `<details>`.

Photo and Receipt tabs are behind `Feature.enabled?`. They do not affect the summary text. The left-hand label stays exact so the existing expand step still finds it.

## Out of scope

- Rewording the measurements disclosure on `_step_0.html.erb` (“− Hide measurements” vs “Collapse”).
- Any other disclosure, the intake tabs, or the search, manual, photo, and receipt forms.
- A JavaScript controller that rewrites the word.
- Adding `aria-expanded`. The native summary already exposes it.
- Changing the left-hand label “+ Add your own items (Search, Manual, Photo, or Receipt)”.
