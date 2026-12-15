# UX-127: Phone nav drops Shop, and Wardrobe labels wrap mid-phrase

Issue: https://github.com/GAInTheHouse/MisfitsAI/issues/127

Viewport that reproduces it: 360px on `/wardrobe`. At 768px (`md`) the header nav is the only nav and the bottom bar is hidden. Both `photo_intake` and `receipts` default to on in `config/features.yml`, so the add panel renders Photo AI, Describe item, and Receipt.

## Problem

Below the `md` breakpoint (768px) the signed-in header nav is `hidden` and the fixed bottom bar is the only way between sections. That bar lists Wardrobe, Calendar, Outfits, and Profile. Shop, which is in the header at 768px and up, is absent, so a primary destination disappears on a phone.

On Wardrobe at 360px the laundry summary and the wear-history link share one flex row. The row is narrower than the two phrases, each item shrinks, and the text wraps on word boundaries inside the item. The status reads `0 in laundry · 3` with `clean` alone on the next line. The link reads `Laundry & Wear History` with the `→` alone underneath.

The same page's "Next: plan your week" button sits in a wrapping flex row aligned to the end of the title block. The button shrinks and its label crowds the "Wardrobe" heading.

The add-item tablist is `flex-wrap`. At 360px the padded section is about 294px wide and the three default tabs need about 308px, so Photo AI and Describe item stay on the first row and Receipt drops alone onto the second. Describe item is the default open panel, so its Manual and Search tabs render as a further row and the controls look scattered.

## Root cause

**Shop is omitted from the phone bar, and it has no active state.**

- `app/views/layouts/application.html.erb` lines 31–37: header nav (`hidden md:flex`) includes Shop (`shop_recommendations_path`, URL `/shop`).
- Same file, lines 57–62: bottom nav (`md:hidden`) renders only Wardrobe, Calendar, Outfits, Profile.
- `app/controllers/application_controller.rb` `current_nav` (lines 14–24) never returns `:shop`, and the header Shop link uses a one-off class instead of `nav_link_class`. A Shop tab would not highlight on `/shop` until that method knows the path.

**Laundry phrases wrap inside the row.**

- `app/views/garments/show.html.erb` line 1: one `flex items-center justify-between` row, no wrap and no `whitespace-nowrap`. Default `flex-shrink: 1` and `min-width: auto` let each child shrink to its longest word. `clean` and `→` are the trailing words, so they land on their own lines. Main `px-4` plus the bar's `px-4` leaves about 296px of inner width at a 360px viewport; the two phrases together need roughly 350px.

**The week CTA crowds the title.**

- `app/views/garments/_status.html.erb` lines 6–13: `flex flex-wrap items-end justify-between gap-3` puts "Next: plan your week" (`btn-primary`, `px-5`) beside the `text-3xl` heading. At 360px the pair does not fit. The button shrinks and `items-end` pins it against the title block. `gap-3` (12px) is the only separation when the button wraps.

**Add tabs wrap one leftover control.**

- `app/views/garments/_add_panel.html.erb` line 12: outer tablist is `flex flex-wrap gap-2`.
- `app/assets/tailwind/application.css` lines 109–111: `.tab` is `px-4 py-2 text-sm`. Three tabs plus two 8px gaps are wider than the panel's inner width at 360px (`main` `px-4`, section `p-4`, 1px border).
- Same partial, lines 33–39: Manual and Search are a nested tablist (`flex gap-2`, no wrap) inside the default Describe panel. They already fit on one row. They look like leftovers because Receipt has already wrapped above them.
- `.tab` is shared with the outfits day tabs (`app/views/outfits/index.html.erb`), which use `flex-1 flex-col` to stack the weekday and the date. A global padding change would hit that control.

## Proposed change

Keep the same five destinations at every width by adding Shop to the bottom bar, in header order: Wardrobe, Shop, Calendar, Outfits, Profile. Five `text-xs` labels fit in a 360px bar (about 210px of text inside ~344px) and still fit at 320px. Give each bottom link `whitespace-nowrap` so a label stays one line. Point the new link at `shop_recommendations_path` with `mobile_tab_class(:shop)`.

Teach `current_nav` to return `:shop` when `request.path` starts with `/shop` (index, `refresh`, and member click/purchase/dismiss). Switch the header Shop link to `nav_link_class(:shop)` so the desktop item uses the same active treatment as the other header links.

Stack the laundry summary as two full lines under `sm`, then one row from `sm` up:

- Container: `flex flex-col items-start gap-1 sm:flex-row sm:items-center sm:justify-between`, keeping the existing border, padding, and type size.
- `whitespace-nowrap` on the status span and on the wear-history link so `clean` and `→` stay with their phrases. At `sm` (640px) the row is wide enough for both phrases side by side.

Stack the wardrobe title and the week CTA the same way: `flex flex-col items-start gap-4 sm:flex-row sm:items-end sm:justify-between`, with `whitespace-nowrap` on the "Next: plan your week" link. The button then sits on its own line under the heading at 360px, with a clear gap, and returns to the trailing end of the row from `sm` up.

Keep each add-tab group on one row with a uniform gap:

- Outer tablist: `flex flex-nowrap items-center gap-1.5 overflow-x-auto sm:gap-2`. Add `whitespace-nowrap shrink-0 max-sm:px-3` on those three buttons only. `px-3` plus `gap-1.5` brings the row to about 280px, inside the ~294px panel. `overflow-x-auto` and `shrink-0` keep Receipt on that row if the font runs wider; the row scrolls instead of dropping one tab.
- Inner Manual / Search tablist: `flex flex-nowrap gap-2` and `whitespace-nowrap` on those two buttons, so that group stays its own row under the open Describe panel.

Leave `.tab` in `application.css` unchanged. Leave the `h-14` spacer under the bottom bar: one line of `text-xs` plus `py-2` stays inside 56px.

## Files to touch

- `app/views/layouts/application.html.erb` — Shop link in the bottom nav, `whitespace-nowrap` on the phone tabs, header Shop class.
- `app/controllers/application_controller.rb` — `:shop` in `current_nav`.
- `app/views/garments/show.html.erb` — laundry summary stacks, then a row from `sm`.
- `app/views/garments/_status.html.erb` — title and week CTA stack, then a row from `sm`. Turbo replacements of `#wardrobe_status` already render this partial (`garments/create.turbo_stream.erb`, `garments/destroy.turbo_stream.erb`).
- `app/views/garments/_add_panel.html.erb` — both tablists stay one row each.

No route, feature-flag, or stylesheet change.

## Risks

- Five nowrap labels can overflow the bar below ~300px. Check 360px and 320px. If 320px overflows, tighten the bar to `justify-between` and `px-1` before adding an overflow menu. An overflow menu hides Shop again, which is the bug.
- `whitespace-nowrap` on the laundry line can overflow if both counts are very large while the row is still in the stacked layout. "999 in laundry · 999 clean" is still under the ~296px inner width. The wear-history label is about 200px and fits on its own line.
- Header Shop will pick up underline / semibold active styles from `nav_link_class` and drop the current `text-gray-700` treatment. That matches Wardrobe, Calendar, Outfits, and Profile.
- `current_nav` must match only `/shop…`. A broader check would mark Shop active on unrelated paths.
- Tighter tab padding is local to the wardrobe add buttons. Changing `.tab` itself would compress the outfits day tabs, which stack two lines inside each tab.
- The bottom bar has no `safe-area-inset-bottom` today. This change does not add a second line, so the `h-14` spacer still clears the bar. Adding inset padding would require a taller spacer in the same change.
- Onboarding (`app/views/onboarding/_step_2.html.erb`) has its own pill tablist. It is out of scope.

## Test plan

- Request spec: signed-in `GET /wardrobe` body includes a bottom nav link to `shop_path` (the `md:hidden` nav) whose visible order is Wardrobe, Shop, Calendar, Outfits, Profile. Header still includes Shop.
- Request or helper spec: `current_nav` is `:shop` for `/shop` and stays `:wardrobe` for `/wardrobe`.
- Cuprite (default window is 1280×900 in `features/support/env.rb`; resize in the scenario):
  1. Signed-in user with a top and a bottom (so "Next: plan your week" renders) and at least one clean and one in-laundry garment. `photo_intake` and `receipts` on.
  2. At 360×800, bottom bar shows Shop and the header nav links are not visible. Shop href is `/shop`. Activating Shop opens the shop page and the Shop tab is the active phone tab.
  3. At 768×800, the header shows Wardrobe, Shop, Calendar, Outfits, Profile, and the bottom bar is not visible.
  4. At 360px on Wardrobe, the laundry status node and the wear-history link each have a single-line height, the link's top is below the status, and the link text still contains `→` in the same node. Widen to `sm` and confirm they share one row.
  5. At 360px, "Next: plan your week" is one line and its top is below the "Wardrobe" heading. At `sm` it sits on the heading's row.
  6. At 360px, Photo AI, Describe item, and Receipt share one `offsetTop`. Manual and Search share a lower `offsetTop`. Describe item remains the selected tab.
- Existing laundry feature (`features/wardrobe/laundry_and_wear_history.feature`) and wardrobe manage feature still pass at the default 1280px window. The manage scenario "The next-step link appears once I own a top and a bottom" covers the CTA copy.
