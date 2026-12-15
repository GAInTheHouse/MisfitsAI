# 169 — “Find my clothes” zero-count status line

Issue: [GAInTheHouse/MisfitsAI#169](https://github.com/GAInTheHouse/MisfitsAI/issues/169)

## Problem

After “Find my clothes” finishes, the line under “Review detected items” reads:

> Checked 1 of 1 photos. 0 had no clothes you were wearing.

The person was wearing clothes, and two garments were detected. The zero is a double negative. It is the first result a new user reads after waiting, and it sounds like the scan failed.

## Root cause

The sentence is not composed in the view. `Wardrobe::ExtractLibraryJob` writes it once, and the review partial prints that stored string.

1. `app/jobs/wardrobe/extract_library_job.rb:55` always appends the skip count:

   ```ruby
   summary = "Checked #{checked} of #{@batch.source_photos.count} photos. #{skipped} had no clothes you were wearing."
   ```

2. `checked` and `skipped` come from `PhotoIntake::BatchAnalyzer` (`extract_library_job.rb:48`, `analyze` at lines 81–88). `BatchAnalyzer::Result` is `items`, `checked`, `skipped`, `stopped_for_quota` (`app/services/wardrobe/photo_intake/batch_analyzer.rb:13`). `finish_one` (`batch_analyzer.rb:90–98`) increments `skipped` when a photo returns no garments, and increments `checked` for every photo that was read.

3. The summary is stored on the batch at `extract_library_job.rb:98`:

   ```ruby
   @batch.update!(status: "ready", progress: DRAFTS_READY_PROGRESS, error: nil, extracted_text_preview: summary)
   ```

4. The library page renders `wardrobe/photo_intakes/batch` (`app/views/wardrobe/photo_libraries/show.html.erb:4`). When the batch is `ready`, that partial renders the review (`app/views/wardrobe/photo_intakes/_batch.html.erb:5–6`). The review heading is “Review detected items” (`_review.html.erb:5`). For a library batch it then prints the preview with no extra wording (`_review.html.erb:12–13`):

   ```erb
   <% if batch.library? && batch.extracted_text_preview.present? %>
     <p class="text-sm text-[var(--muted)]"><%= batch.extracted_text_preview %></p>
   <% end %>
   ```

   “Find my clothes” is the library submit button (`app/views/wardrobe/photo_intakes/_upload_form.html.erb:33`). Onboarding and the closet Photo tab both land on this batch page.

When every photo contains clothes, `skipped` is `0`, so the stored sentence is “0 had no clothes you were wearing.” The view has no branch that hides it.

A different writer fills the same column while the spinner is up. `IntakeBatchJobSupport#report_photo_progress` (`app/jobs/concerns/intake_batch_job_support.rb:41–44`) sets `extracted_text_preview` to `"Checked #{checked} of #{total}"` (no “photos”, no skip clause). `_batch.html.erb:20–21` shows that only while the batch is still processing. The ready update at line 98 replaces it. The bug is the ready sentence.

The success path never builds this summary for an empty result. No garments fails earlier with `NO_GARMENTS` (`extract_library_job.rb:50`). Every remaining garment already owned fails with `ALREADY_OWNED` (`extract_library_job.rb:53`). The ready line always describes at least one draft.

## Proposed fix

Change only the ready summary in `ExtractLibraryJob`. Keep the existing lead-in. Add the number of garments the review will show. Append the skip sentence only when `skipped` is positive.

Garment count is `unique.size` after `PhotoIntake::Dedupe.call` (`extract_library_job.rb:52`), not `collected.size`. Dedupe collapses the same garment across photos and drops clothes already in the wardrobe (`app/services/wardrobe/photo_intake/dedupe.rb:6–12`). That size is the number of cards under the heading. The library job calls `Dedupe` with the default `drop_owned: true`.

Suggested helper, called with `checked`, `@batch.source_photos.count`, `unique.size`, and `skipped`:

```ruby
def library_summary(checked:, total:, found:, skipped:)
  parts = [
    "Checked #{checked} of #{total} photos.",
    "Found #{found} #{'garment'.pluralize(found)}."
  ]
  parts << "#{skipped} had no clothes you were wearing." if skipped.positive?
  parts.join(" ")
end
```

`String#pluralize` matches other user-facing counts (for example `Profiles::FaceReferences`).

Examples:

| Case | Preview |
| --- | --- |
| Issue report: 1 photo checked, 2 drafts, 0 skipped | Checked 1 of 1 photos. Found 2 garments. |
| One draft | Checked 1 of 1 photos. Found 1 garment. |
| Current job spec: 2 photos, 2 drafts, 0 skipped | Checked 2 of 2 photos. Found 2 garments. |
| One photo had no clothes | Checked 2 of 2 photos. Found 2 garments. 1 had no clothes you were wearing. |
| Quota stopped early (`checked` < total, items kept) | Checked 1 of 2 photos. Found 2 garments. |

Issue #169’s illustration, “Found 2 items in 1 photo.”, is the same idea. Keep “Checked N of M photos” so the ready line stays tied to the count the job already computes, including a partial check. Use “garment” / “garments” for the draft count. Leave “1 of 1 photos” as it is; the bug is the second sentence, and existing specs assert the “Checked N of N photos” prefix.

Do not parse or hide the sentence in `_review.html.erb`. The column is what the page, the Turbo replace (`broadcast_batch`), and later reads all share. Fixing the writer keeps them the same.

## Files

- `app/jobs/wardrobe/extract_library_job.rb` — replace the string at line 55 (a private `library_summary` next to `create_drafts` is enough). Pass `unique.size`.
- `spec/jobs/wardrobe/extract_library_job_spec.rb` — tighten the ready-preview expectations (lines 35 and 97 today only require `"Checked 2 of 2 photos"`).

No view, controller, or schema change. `_review.html.erb:12–13` already prints `extracted_text_preview`.

## Tests

In `spec/jobs/wardrobe/extract_library_job_spec.rb`:

- The existing two-photo example (fake extraction returns a sweater and jeans for each photo; dedupe leaves two drafts; both photos have clothes). Expect the full preview `Checked 2 of 2 photos. Found 2 garments.` and expect it not to include `had no clothes`.
- “does not draft a garment the user already owns” leaves one draft (`Straight Jeans`). Expect `Found 1 garment.`
- One photo returns `{ "items" => [] }` and the other returns garments. Expect the skip sentence, for example `1 had no clothes you were wearing.`, and still expect `Found` to match the draft count.
- Leave the in-progress assertion `expect(previews).to include("Checked 1 of 2")` as it is. That value comes from `report_photo_progress`, not the ready summary.
- The “none of the photos show clothes” example should still fail with `NO_GARMENTS` and not store this summary.

Run `bundle exec rspec spec/jobs/wardrobe/extract_library_job_spec.rb`.

## Risks

- A preview written before this change stays on the batch until that batch is replaced. In-flight libraries are short-lived; no backfill.
- `found` must be the post-dedupe draft count. Counting raw analyzer items would disagree with the cards when the same garment appears twice or is already owned.
- Pluralization: `1 garment` vs `2 garments`. The skip clause stays unpluralized (`1 had no clothes you were wearing.`) so it matches today’s wording whenever it is shown.
- `checked` can be lower than `source_photos.count` when the daily quota stops the batch after some photos succeed. Keep both numbers. Do not assume they are equal.

## Out of scope

- `IntakeBatchJobSupport#report_photo_progress` and the spinner line in `_batch.html.erb:20–21`. That copy is `"Checked N of M"` while analysis is still running.
- `Wardrobe::ExtractGarmentsJob#perform_many` (`extract_garments_job.rb:78`), which stores `"Checked N of M photos."` for ordinary multi-photo intake and has no skip sentence. The review partial shows `extracted_text_preview` only when `batch.library?`.
- Failure copy: `NO_GARMENTS`, `ALREADY_OWNED`, quota, unreadable photos, missing face photos.
- Receipt previews, the 600-character `extracted_text_preview` normalizer, and any change to detection or dedupe.
