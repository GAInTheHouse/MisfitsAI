# UX #133: Avatar still says Generate, and Remove does not name the photo

GitHub: GAInTheHouse/MisfitsAI#133. Profile, Photos of you, 1280px viewport.

## Problem

When an illustrated avatar already exists, Profile still offers a primary button labeled **Generate avatar** in the same block that says the avatar is ready. The four face photos each have a control named only **Remove**, and every image has the same alt text, **Photo of your face**. The count line ("4 of 4 saved") and the full-state hint ("You have 4 photos saved. Remove one to add another.") are already clear. The actions are not.

"Generate avatar" sounds like no portrait exists yet. "Remove" is risky when the four photos are not the same person and a keyboard or screen-reader user cannot tell which photo the focused button will delete.

## Root cause

The ready layout and the submit label are written in two partials and never agree.

- `app/views/profiles/show.html.erb` renders `profiles/face_references`, then (when the avatar feature is on) `avatars/avatar_section` inside the `profile_avatar` frame.
- `app/views/avatars/_avatar_section.html.erb` (ready branch, around the "Your illustrated avatar is ready." paragraph) always renders `avatars/upload_form`. It does not change the action label and does not say that a new drawing replaces the current picture.
- `app/views/avatars/_upload_form.html.erb` hardcodes the submit button as **Generate avatar** for every state. When face photos exist it adds "We'll use the photos of you already saved." That sentence is what sits under the ready line. The same partial is also used for the empty and failed states, which is why the label cannot stay a single string.
- `app/views/profiles/_face_references.html.erb` loops `profile.face_references.attachments` with no index. Every `image_tag` uses `alt: "Photo of your face"`. Every `button_to` uses the literal **"Remove"** and posts to `face_reference_path(attachment)`. The buttons differ only by URL, not by accessible name.

The same face-photo partial is also rendered from `app/views/onboarding/_step_2.html.erb` and `app/views/onboarding/_step_4.html.erb`. Step 4 also renders `avatars/avatar_section`. Garment remove buttons in `app/views/onboarding/_step_3.html.erb` are a different control and are out of scope.

No controller change is required for the avatar action. `AvatarsController#create` already calls `Avatars::SelfieUpload.enqueue_saved!` when face photos are attached (or `enqueue!` for a new selfie). Both set `avatar_status` to `pending` and enqueue `Avatars::GenerateAvatarJob`, which attaches a new portrait on success. The job's early return when status is still `ready` does not block this path, because create flips status to `pending` first.

## Proposed change

Copy and labels only. Keep the existing POST targets.

1. In the ready branch of `app/views/avatars/_avatar_section.html.erb`, keep "Your illustrated avatar is ready." and add a sentence that regenerating replaces the current picture. Suggested copy: "Regenerating replaces the current picture."
2. In `app/views/avatars/_upload_form.html.erb`, label the submit button **Regenerate avatar** only when `profile.avatar_status == "ready"` and `profile.avatar.attached?`. Leave **Generate avatar** for `none`, `failed`, and any ready-without-attachment case. Keep "We'll use the photos of you already saved." when face photos exist. Do not key the label on `avatar.attached?` alone: a failed retry can leave the previous blob attached while status is `failed`, and that screen should still say Generate next to the error.
3. In `app/views/profiles/_face_references.html.erb`, number photos in a stable order. Iterate `attachments.order(:id)` (the same order `Avatars::GenerateAvatarJob#reference_images` uses) with `each_with_index`. Use the current count, not `Profiles::FaceReferences::LIMIT`, so two photos read "1 of 2" and four read "2 of 4" as in the issue.
   - Button text: `Remove photo #{n} of #{total}` (visible text, not an `aria-label` on a button that still says Remove). Sighted users need the position too.
   - Image alt: `Photo #{n} of #{total} of your face`.

## Files to touch

Application:

- `app/views/avatars/_avatar_section.html.erb`
- `app/views/avatars/_upload_form.html.erb`
- `app/views/profiles/_face_references.html.erb`

Tests that will otherwise miss the new names, or that should lock them in:

- `spec/requests/avatars_spec.rb` (or a profile request example): ready avatar asserts the regenerate label and the replacement sentence; no avatar and failed status still say Generate avatar.
- `spec/requests/face_references_spec.rb`: the example that expects the body to include "Photo of your face" still passes if the new alt merely contains that phrase. Assert the positional alt and `Remove photo 1 of 1` (and a four-photo case for `Remove photo 2 of 4`).
- `features/avatar/avatar.feature`: add a ready-avatar scenario. The existing "Saved face photos replace the selfie upload" scenario has no avatar yet and must keep seeing Generate avatar.
- `features/step_definitions/profile_steps.rb` and `features/profile/profile.feature`: the remove step clicks the bare word Remove inside `#face_references`. Point it at the positional label and cover a second photo.

Do not change `AvatarsController`, `FaceReferencesController`, `Avatars::SelfieUpload`, or `GenerateAvatarJob`. Do not change the garment Remove buttons.

## Risks

- `Then I should see "Generate avatar"` uses `page.has_content?`, which matches a substring. **Regenerate avatar** contains **Generate avatar**. Assert the ready state with `have_button("Regenerate avatar", exact: true)` and `have_no_button("Generate avatar", exact: true)`. The first-upload steps in `features/step_definitions/avatar_steps.rb` click **Generate avatar** before a portrait exists; those stay valid if the empty state label is unchanged.
- `click_button "Remove"` is an inexact match, so **Remove photo 1 of 1** still satisfies the current one-photo scenario. It becomes ambiguous if another Remove sits in the same scope. The face-photo step is already scoped to `#face_references`; update it anyway.
- The face-photo partial is shared with onboarding steps 2 and 4, so those pages pick up the longer labels. That is intended. Confirm no onboarding scenario requires the exact button name Remove inside `#face_references`.
- Each remove control sits under an 80px thumbnail (`w-20`, `space-y-1`, `flex-wrap`). "Remove photo 4 of 4" is wider than "Remove". Check the 1280px Profile layout so the four labels stay readable and do not overflow the card.
- Numbering must follow `order(:id)`. An unordered `attachments` relation can disagree with the order the job uses, and a reload could renumber the same photo.

## Test plan

- Request: profile with no avatar and with saved face photos shows a **Generate avatar** button and does not show the replacement sentence.
- Request: profile with `avatar_status: "ready"` and an attached avatar shows **Regenerate avatar** and "Regenerating replaces the current picture." A `failed` profile that still has an old avatar blob still shows **Generate avatar** beside the error.
- Request: one saved face photo renders alt "Photo 1 of 1 of your face" and a button "Remove photo 1 of 1". Four saved photos render "Remove photo 1 of 4" through "Remove photo 4 of 4", with matching alts, and no submit control whose text is only Remove.
- Cucumber: `features/avatar/avatar.feature` first-upload and "saved face photos, no avatar yet" still pass. A new scenario with a ready avatar expects the regenerate button by exact name.
- Cucumber: `features/profile/profile.feature` still removes the photo it names ("Removed that photo." and the attachment count). With two or more photos, activating "Remove photo 2 of N" deletes the second `order(:id)` attachment only.
- Manual, Profile at 1280px: the ready avatar block does not say Generate; tabbing the four remove controls announces a different photo each time.
- Run `spec/requests/avatars_spec.rb`, `spec/requests/face_references_spec.rb`, `features/avatar/avatar.feature`, and the face-photo scenarios in `features/profile/profile.feature`.
