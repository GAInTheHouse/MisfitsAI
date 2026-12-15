# UX-126: Sunday is cut off the outfits day bar at 360px

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/126

Viewport that reproduces it: 360px on `/outfits`, with a week of outfits so the day bar renders. At 768px and 1280px all seven days fit. The week in the report is Mon 14 through Sun 20, and the selected day is Monday (`OutfitsController#index` defaults `@selected_day` to today).

## Problem

The day bar under "Tap a day to see that day's outfits" does not keep Sunday inside the control, and the page does not scroll sideways to reveal it.

At 360px the bar shows Mon 14 through Sat 19 intact. Sunday's button starts inside the bar and continues past its right border. With Monday selected (font-weight 600) and Avenir Next, the "Sun" glyphs end about 5px past that border and "20" ends on the border, so the edge cuts through the label and the date. The Sunday button's right edge is still inside the viewport (about 341px in a 360px window), so `document.documentElement.scrollWidth` stays 360. There is no scrollbar on the page and no scrollbar on the bar. The Sunday `<button role="tab">` stays in the accessibility tree and can take keyboard focus while it looks broken.

"Week at a glance" lower on the page already lists Sunday on its own row. That does not fix the bar, which is the control the hint tells people to tap.

## Root cause

The bar is a single nowrap flex row of seven content-sized tabs, inside two layers of `px-4`, with no horizontal scrollport.

**The row cannot shrink below the labels, and it does not scroll.**

- `app/views/outfits/index.html.erb` lines 33–36: the tablist is `flex gap-1 p-1.5 rounded-2xl border`. `flex` is `flex-wrap: nowrap`. There is no `overflow-x-auto`. Computed `overflow-x` is `visible`.
- Same file, lines 40–51: each day is a `<button class="tab flex-1 flex-col ... px-2 py-2">` with two lines (`%a` and `%-d`) and a 4px dot. `flex-1` is `flex: 1 1 0%`. The used `min-width` is `auto`, so each button's floor is its label plus horizontal padding. Measured widths at 360px equal label width + 16px (Mon 45.6, Tue 38.9, Wed 46.0, Thu 40.0, Fri 31.8, Sat 35.7, Sun 40.2). They are not equal columns. Their sum, plus six `gap-1` (4px) gaps, is wider than the bar: tablist `clientWidth` 294 and `scrollWidth` 308.
- `app/assets/tailwind/application.css` lines 109–111: `.tab` applies `px-4 py-2`. Those properties sit in the components layer. The button's `px-2` utility wins, so the padding that actually applies is 8px per side, not 16px. Changing `.tab`'s padding would not fix this bar, and `.tab` is shared with the wardrobe add tabs and onboarding.

**The bar is only 296px wide at a 360px viewport.**

- `app/views/layouts/application.html.erb` line 51: `<main>` is `w-full max-w-5xl px-4`, so the main content box is 328px.
- `app/views/outfits/index.html.erb` line 4: the page wrapper adds another `px-4` (`max-w-3xl mx-auto px-4 py-8`). The tablist's border box is 296px. Its own 1px border and `p-1.5` (6px) sit inside that.

Saturday's box ends near 297px, inside the bar (right edge 328px). Sunday's box runs from about 301px to 341px. The border cuts the weekday. A hit-test just outside the border still lands on the Sunday label, so the extra ink is painted into the page padding. It is not `overflow: hidden` on the bar. It also never reaches x=360, which is why the document does not scroll. `app/javascript/controllers/shared/tabs_controller.js` only calls `scrollIntoView` when a row in "Week at a glance" selects a day (lines 17–19), and the bar is not a scroll container, so that call cannot bring Sunday inside the border.

At 768px the same tablist is 704px wide and the seven buttons grow to equal ~95px columns. At 1280px `max-w-3xl` caps the wrapper at 768px, the tablist is 736px, and the columns are ~100px. Sunday sits about 7px inside the bar's padding at both widths. Bold (`font-weight: 600` on `.tab.active`, lines 124–128) adds well under 1px. It is not the overflow.

## Proposed change

Keep the seven days on one row. Make 360px fit them, and if a narrower width or a wider font still overflows, scroll the bar instead of painting through the border. Leave `.tab` and the outfits page's `px-4` alone. Dropping the page padding would widen every card and the week list to hide a ~14px overflow.

In `app/views/outfits/index.html.erb` only:

- Tablist classes: add `overflow-x-auto` to `flex gap-1 p-1.5 rounded-2xl border mb-6`.
- Day buttons: change `px-2` to `px-1`, and add `min-w-fit`. Keep `flex-1 flex-col justify-center gap-0.5 rounded-xl py-2 text-center`.
- Add `whitespace-nowrap` on the weekday span and the date span.

`px-1` cuts the horizontal padding from 16px to 8px per button. The seven labels are about 166px together (Avenir Next, 14px, Monday at 600). With 8px padding, 24px of gaps, and 14px of tablist border plus padding, the row's minimum is about 260px, under the 296px bar. `flex-1` then shares the leftover space, so Sunday's border box stays inside the bar. At 768px and 1280px every minimum is far below the equal `flex-basis: 0%` column, so those layouts stay even and do not grow a scrollbar.

`min-w-fit` plus `overflow-x-auto` is the fallback. A wider font, or a viewport near 320px, keeps each label intact and scrolls the bar by that overflow instead of crossing the border. `whitespace-nowrap` keeps "Mon" on one line so the minimum stays the word, not a wrapped letter.

In `app/javascript/controllers/shared/tabs_controller.js`, after `refresh()` updates `aria-selected`, scroll the active tab with `scrollIntoView({ block: "nearest", inline: "nearest" })`. Add `inline: "nearest"` to the existing glance-row call as well. When the bar does not overflow, this does not move the page. When it does, opening `/outfits?day=6` shows Sunday inside the scroller instead of leaving it at `scrollLeft` 0.

## Files to touch

- `app/views/outfits/index.html.erb` — tablist `overflow-x-auto`, day buttons `px-1 min-w-fit`, `whitespace-nowrap` on the two label spans.
- `app/javascript/controllers/shared/tabs_controller.js` — `inline: "nearest"` so the selected day is scrolled into the bar.

No change to `app/assets/tailwind/application.css`, the layout's `px-4`, or the outfits wrapper's `px-4`.

## Risks

- `overflow-x: auto` makes a paired `overflow-y: visible` compute to `auto`. The bar's content is not taller than the box, and `p-1.5` (6px) covers the 2px focus outline (`.tab:focus-visible` in `application.css` lines 119–122). Confirm there is no vertical scrollbar and the focus ring is still visible on the first and last day.
- At 360px the buttons stay a few pixels uneven, because `min-width: fit-content` differs ("Wed" is wider than "Fri") and there is only about 36px of free space to share. They are already uneven today. At 768px and 1280px the free space dominates and the columns stay equal. Check that those widths do not pick up a scrollbar.
- `px-1` is local to these buttons. It does not change `.tab`, so the wardrobe add tabs and onboarding pills keep `px-4`.
- `scrollIntoView({ block: "nearest", inline: "nearest" })` on the shared controller is a no-op for tablists that are not scrollports (wardrobe add panel, onboarding). Confirm a tab click there does not jump the page.
- Overlay scrollbars stay hidden until a drag. That only matters when the row actually overflows. At 360px with `px-1` it should not.
- The page padding is what makes the bar 296px rather than 328px. Leave it. Removing it changes the outfits column at every width.

## Test plan

- [ ] At 360px on `/outfits` with seven days of outfits, Mon through Sun, including both letters and the date, sit fully inside the bar. `document.documentElement.scrollWidth` equals the viewport. No page-level horizontal scrollbar.
- [ ] Select Sunday from the bar and from "Week at a glance". The Sunday tab is fully inside the bar, `aria-selected="true"`, and that day's outfits show.
- [ ] Keyboard: Tab to Sunday, confirm the focus ring is visible, activate it, and confirm the Sunday panel opens.
- [ ] At 768px and 1280px the seven tabs are one even row, Sunday is fully inside, and the bar does not show a scrollbar.
- [ ] At 320px, Sunday is either fully inside the bar or reachable by scrolling the bar itself. The page still does not scroll sideways.
- [ ] Wardrobe add-garment tabs and onboarding pills are unchanged.
- [ ] `spec/requests/planner/outfits_tabs_spec.rb` still passes. A request spec cannot see the 360px layout; check the widths in the browser. Cuprite's default window is 1280×900 (`features/support/env.rb`).
