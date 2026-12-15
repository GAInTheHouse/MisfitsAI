# 177 — Search failure state

Issue: [GAInTheHouse/MisfitsAI#177](https://github.com/GAInTheHouse/MisfitsAI/issues/177). The idle-button problem for every long-running control, including Generate outfits, is [#119](https://github.com/GAInTheHouse/MisfitsAI/issues/119). This plan covers the failure copy, and the busy state on the garment search form only. It does not redesign the other buttons.

## Problem

On the onboarding closet step (Search tab), the first search for a new account failed with the red line “Garment search request failed. Please retry.” The Search control stayed labeled Search for the whole request, with no progress text. The form still showed Levi's, 501 jeans, Bottom, and Men. Submitting those same words again returned 8 results.

A person adding a first garment gets a red error, no sign the app was working, and no reason to believe the words were fine.

## Root cause

The sentence is the transport-failure message. The query was not rejected.

- `REQUEST_FAILED = "Garment search request failed. Please retry."` at `app/services/wardrobe/search/image_search.rb:26`.
- `fetch_page` raises it only for `Faraday::TimeoutError` and `Faraday::ConnectionFailed`, with status `:gateway_timeout` (`image_search.rb:111-113`). The exception class is logged (`image_search.rb:112`). The page receives `user_message` (`app/models/application_error.rb:4-8`).
- Open timeout is 4s and read timeout is 8s (`image_search.rb:17-18`, applied at `image_search.rb:154-159`). The search runs inside the request (`image_search.rb:5-6`). A page-2 failure is swallowed and page 1 is kept (`image_search.rb:68-76`), so this sentence means the first SerpAPI call timed out or never connected.
- HTTP errors, a SerpAPI `error` payload, and invalid JSON use `PROVIDER_FAILED` (`image_search.rb:105-107`, `119-126`). A blank query and a missing key use the other two constants (`image_search.rb:42-45`).
- `Wardrobe::SearchesController` rescues `Wardrobe::Search::Error` (`app/controllers/wardrobe/searches_controller.rb:8`). `create` (`searches_controller.rb:16-22`) joins brand and keywords and passes color, material, kind, and gender. Category, formality, and seasonality stay on `@search` for “Add to wardrobe”; they are not sent to SerpAPI. `render_search_error` (`searches_controller.rb:48-53`) sets `@search` and `@error`, then `render :create, status: error.status`.
- `app/views/wardrobe/searches/create.html.erb:3-5` wraps `wardrobe/searches/_results` in `turbo-frame#garment_search_results`. The alert is `_results.html.erb:3-4` (`role="alert"`, `color: var(--error)`). turbo-rails 2.0.23 still paints that frame from a 504 HTML body, because the frame controller loads the HTML rather than requiring a 2xx. The form sits outside the frame, so the fields stay filled. There is no second button; the same form is the retry.
- The same words succeed on the next submit because a raised error is not stored by `Rails.cache.fetch` (`image_search.rb:47-48`). The next POST is a new SerpAPI call. `spec/services/wardrobe/search/image_search_spec.rb:200-205` pins “does not cache errors” for HTTP 500; a timeout leaves the cache empty for the same reason. Nothing retries page 1 before raising.

Busy state on this form (main, which does not contain the #119 branch):

- The control is `f.submit "Search"` (`app/views/wardrobe/searches/_form.html.erb:63`). The form’s only Turbo data is `data-turbo-frame="garment_search_results"` (`_form.html.erb:3-5`). No Stimulus controller is attached. `app/javascript/controllers/shared/file_upload_controller.js` is the upload busy state and is not used here.
- `config/application.rb` uses `config.load_defaults 8.0` and does not turn off automatic submit disabling, so Rails renders `data-disable-with="Search"` (the idle label). Turbo does not read `data-disable-with`. It changes the caption only for `data-turbo-submits-with`, which this form does not set, so the value stays Search.
- For the life of the fetch, Turbo’s default submitter mode sets `disabled` on `event.submitter` and `aria-busy` on the form, then clears both when the response finishes. `.btn-primary` (`app/assets/tailwind/application.css:43-47`) sets its own background and color and has no `:disabled` rule, so the disabled control looks like the idle one. The results frame starts empty (`app/views/onboarding/_step_2.html.erb:52-54`, `app/views/garments/_add_panel.html.erb:46-47`, `app/views/wardrobe/searches/new.html.erb:6`). #177 recorded the control as still enabled and still labeled Search. #119 recorded the same control as disabled with the label unchanged. The label and the colors do not move in either report. Once the 504 frame renders, Turbo enables the control again and it still says Search, next to the red line.

#119 already specifies the search busy state, on branch `ux/119-loading-feedback` (not merged to main): `data-turbo-submits-with="Searching…"` on this submit, plus `app/views/wardrobe/searches/_results_frame.html.erb`, a spinner sibling of the frame, shown with `.search-results-slot:has(turbo-frame[busy])`. That branch does not change `REQUEST_FAILED`.

## Proposed fix

1. Failure copy. Change `REQUEST_FAILED` to: `Search didn't respond. Your words are still here, so choose Search to try again.` Keep status `:gateway_timeout`, keep `render :create`, and keep the alert in `_results.html.erb`. The form outside the frame stays the retry. Do not add another button. Leave `PROVIDER_FAILED`, `NOT_CONFIGURED`, and `MISSING_QUERY` alone.
2. Busy state on this form, by following #119’s search section rather than a new controller. If `ux/119-loading-feedback` is already on the branch you are fixing:
   - Do not touch the submit label, `_results_frame.html.erb`, or the `[busy]` CSS again.
   - Confirm the onboarding closet step renders that partial, so the reported page gets “Searching…” on the button and in `.search-pending` until the 504 frame replaces the results.
3. If #119 has not landed, add only its search pieces, and leave Generate outfits to #119:
   - `_form.html.erb`: `data: { turbo_submits_with: "Searching…" }` on the submit input. Leave `data-disable-with` alone. Turbo writes the temporary value after it builds `FormData`; `SearchesController` does not read `params[:commit]`.
   - Add `_results_frame.html.erb` with `.search-pending` (the existing `shared/_spinner`, message “Searching…”) as a sibling of `turbo_frame_tag "garment_search_results"`, and render that partial at the three call sites above. The status has to stay outside the frame: `create` replaces the frame’s children, so a placeholder inside it disappears after the first response and the next search has nowhere to say Searching….
   - In `application.css`, next to `.spinner`, show `.search-pending` only while the slot `:has(turbo-frame[busy])`, and hide the frame for that same interval so a previous result does not sit there as if it were the new answer. Use `display`, not the `hidden` attribute: Tailwind preflight sets `[hidden] { display: none !important }`. `[busy]` is set for an error render too, so the spinner stays up until the new alert is in the frame.
4. Do not retry SerpAPI inside `ImageSearch`. A user’s second submit is already a fresh call, and a second automatic attempt plus page-2 backfill can pass the router budget in `image_search.rb:5-6`.

## Files

- `app/services/wardrobe/search/image_search.rb` — `REQUEST_FAILED` only. This is the change that is always in scope.
- Search busy state, only when #119 is not already merged: `app/views/wardrobe/searches/_form.html.erb`, new `app/views/wardrobe/searches/_results_frame.html.erb`, `app/views/onboarding/_step_2.html.erb`, `app/views/garments/_add_panel.html.erb`, `app/views/wardrobe/searches/new.html.erb`, and the `.search-results-slot` rules in `app/assets/tailwind/application.css`.
- Specs and the feature under Tests.
- Not in this issue: `app/views/week_plans/show.html.erb`, `.generate-outfits`, or a shared button component.

## Tests

- `spec/requests/wardrobe/searches_spec.rb:107-111` — the new sentence and status 504.
- `spec/services/wardrobe/search/image_search_spec.rb:168-176` — the new `user_message` and `:gateway_timeout` for a timeout and for `Faraday::ConnectionFailed`. Leave the “does not cache errors” example green.
- `features/wardrobe/search.feature:51-55` — the timeout scenario sees the new sentence, and the brand and keywords fields are still filled.
- Busy state, only if this change is also what adds it: `GET /wardrobe` and `GET /wardrobe/searches/new` include `data-turbo-submits-with="Searching…"`, one `turbo-frame#garment_search_results`, and `.search-pending` as a sibling of that frame. The submit `value` stays `Search`. One `@javascript` scenario submits against a paused SerpAPI stub and sees “Searching…” on the button and in `.search-pending`, then sees the alert (or the results) and the button reading Search again. Rack::Test does not run Turbo, so it cannot prove the caption change.
- Run the search request spec, the image-search service spec, and `features/wardrobe/search.feature`.

## Risks

- Three examples assert the old sentence. Changing the constant without them fails CI.
- `data: { disable_with: "Searching…" }` only sets an attribute Turbo ignores. The attribute that changes the label is `data-turbo-submits-with`.
- A status node inside the results frame is gone after the first response. The second search then has no Searching… line. Keep it a sibling.
- Hiding the frame while it is `[busy]` is what stops stale cards from looking like the new answer. The spinner has to be outside the frame or that rule hides it too.
- Each page renders the results frame once. A second `id="garment_search_results"` makes the form update the wrong frame.
- An in-process retry of a full 8s read, then page-2 backfill, can run past Heroku’s 30s router limit. This plan does not add that retry.
- Implementing the busy state here and again on the #119 branch will conflict on `_form.html.erb` and the three call sites. Take the search markup from whichever of the two lands second, and do not also edit Generate outfits.

## Out of scope

- #119’s Generate outfits work, Regenerate week, and any shared treatment of every long-running button.
- `PROVIDER_FAILED` (“Garment search provider failed. Try again later.”), `NOT_CONFIGURED`, and `MISSING_QUERY`.
- Moving search off the request, changing the 4s/8s timeouts, caching failures, or the rack-attack 429 body (`config/initializers/rack_attack.rb:56-58`), which is a different response from this 504.
- Sending category, formality, or seasonality to SerpAPI. They are stored for the add step and did not produce this sentence.
