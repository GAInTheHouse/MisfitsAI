# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Photo intake", type: :request do
  include ActiveJob::TestHelper
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user, :onboarded) }
  let(:photo) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg") }

  before { sign_in user }

  def ready_batch(owner: user, drafts: 2)
    batch = create(:intake_batch, user: owner, status: "ready")
    drafts.times do |i|
      create(:garment_draft, :ready, intake_batch: batch, position: i,
                                     attrs: { "name" => "Item #{i}", "category" => "top", "color_primary" => "blue" })
    end
    batch
  end

  def attach_image(draft)
    draft.image.attach(io: File.open(Rails.root.join("spec/fixtures/files/garment.jpg")), filename: "d.jpg",
                       content_type: "image/jpeg")
  end

  describe "GET /wardrobe/photo_intakes/new" do
    it "sends Photos of you to Profile outside the photo frame" do
      get new_wardrobe_photo_intake_path
      expect(response.body).to include("<h2 class=\"font-semibold\">Photos of clothes</h2>")
      expect(response.body).to match(/class="btn-primary[^"]*"[^>]*>Analyze photos of clothes/)
      expect(response.body).to include("<h2 class=\"font-semibold\">Photos of you wearing clothes</h2>")
      expect(response.body).not_to include('id="library_photos"')
      expect(response.body).to include(">Photos of you</a>")
      expect(response.body).to include('href="/profile#face_references"')
      expect(response.body).to include('data-turbo-frame="_top"')
      expect(response.body).to include('name="photo[]"')
      expect(response.body).to include('action="/wardrobe/photo_intakes"')
      expect(response.body).to include("Up to 30 photos")
      expect(response.body).to include('data-controller="shared--file-upload"')
      expect(response.body).to include('data-shared--file-upload-target="status"')
      expect(Nokogiri::HTML5(response.body).at_css("input[name='photo[]']")["required"]).to be_nil
    end

    it "names the library file input so every selected photo is submitted" do
      user.profile.face_references.attach(
        Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")
      )

      get new_wardrobe_photo_intake_path

      expect(response.body).to include("<h2 class=\"font-semibold\">Photos of clothes</h2>")
      expect(response.body).to match(/class="btn-primary[^"]*"[^>]*>Analyze photos of clothes/)
      expect(response.body).to include("<h2 class=\"font-semibold\">Photos of you wearing clothes</h2>")
      expect(response.body).to match(/class="btn-ghost[^"]*"[^>]*>Analyze photos of you wearing clothes/)
      expect(response.body).to include('id="library_photos"')
      expect(response.body).to include('name="photos[]"')
      expect(response.body).to include('action="/wardrobe/photo_libraries"')
      expect(response.body).to include('name="photo[]"')
      expect(response.body).to include('action="/wardrobe/photo_intakes"')
      expect(response.body).to include('data-shared--file-upload-target="status"')
      expect(Nokogiri::HTML5(response.body).at_css("#library_photos")["required"]).to be_nil
    end
  end

  describe "upload (POST /wardrobe/photo_intakes)" do
    it "creates a processing photo batch with the photo and queues the analysis" do
      expect { post wardrobe_photo_intakes_path, params: { photo: photo } }
        .to change(user.intake_batches, :count).by(1).and have_enqueued_job(Wardrobe::ExtractGarmentsJob)
      batch = user.intake_batches.last
      expect(batch).to have_attributes(kind: "photo", status: "processing")
      expect(batch.source_photos.count).to eq(1)
      expect(response).to redirect_to(wardrobe_photo_intake_path(batch))
    end

    it "stores every outfit photo on one batch" do
      other = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/garment.jpg"), "image/jpeg")

      expect { post wardrobe_photo_intakes_path, params: { photo: [ photo, other ] } }
        .to change(user.intake_batches, :count).by(1).and have_enqueued_job(Wardrobe::ExtractGarmentsJob).once

      batch = user.intake_batches.last
      expect(batch.source_photos.count).to eq(2)
      expect(response).to redirect_to(wardrobe_photo_intake_path(batch))
    end

    it "rejects more than 30 photos" do
      files = Array.new(31) { photo }

      post wardrobe_photo_intakes_path, params: { photo: files }

      expect(response.body).to include("Choose up to 30 photos")
      expect(IntakeBatch.count).to eq(0)
    end

    it "rejects a file over 15 MB" do
      big = Tempfile.new([ "big", ".jpg" ]).tap { _1.binmode; _1.write("\xFF\xD8\xFF".b + ("0" * 16.megabytes)); _1.rewind }
      post wardrobe_photo_intakes_path, params: { photo: Rack::Test::UploadedFile.new(big.path, "image/jpeg") }
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Image too large")
      expect(IntakeBatch.count).to eq(0)
    end

    it "rejects a file that is not an image, whatever its name and Content-Type say" do
      fake = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/not_an_image.txt"), "image/jpeg",
                                          original_filename: "photo.jpg")
      post wardrobe_photo_intakes_path, params: { photo: fake }
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Please upload a JPEG, PNG, WebP or HEIC image")
      expect(IntakeBatch.count).to eq(0)
    end

    it "rejects an empty file and a missing file" do
      empty = Tempfile.new([ "empty", ".jpg" ])
      post wardrobe_photo_intakes_path, params: { photo: Rack::Test::UploadedFile.new(empty.path, "image/jpeg") }
      expect(response.body).to include("Uploaded file is empty")
      post wardrobe_photo_intakes_path
      expect(response.body).to include("Choose a photo to upload")
      document = Nokogiri::HTML5(response.body)
      alert = document.at_css("#outfit_photo_error")
      expect(alert.text).to include("Choose a photo to upload")
      expect(alert.previous_element["id"]).to eq("photo")
      expect(document.at_css("#photo")["aria-invalid"]).to eq("true")
      expect(document.at_css("#photo")["aria-describedby"]).to include("outfit_photo_error", "outfit_photo_hint")
      expect(document.at_css("#photo_library_form [role=alert]")).to be_nil
      expect(document.css("[role=alert]").size).to eq(1)
      expect(IntakeBatch.count).to eq(0)
    end

    it "is not available when the photo_intake feature is off" do
      allow(Feature).to receive(:enabled?).and_call_original
      allow(Feature).to receive(:enabled?).with(:photo_intake).and_return(false)
      post wardrobe_photo_intakes_path, params: { photo: photo }
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "GET /wardrobe/photo_intakes/:id" do
    it "shows the scanning card while processing" do
      batch = create(:intake_batch, user: user, status: "processing")
      get wardrobe_photo_intake_path(batch)
      expect(response.body).to include("Scanning your photo", 'turbo-frame id="photo_intake"')
    end

    it "shows the review with low-confidence flags when ready" do
      batch = ready_batch
      batch.garment_drafts.first.update!(attrs: batch.garment_drafts.first.attrs.merge("needs_confirmation" => true))
      get wardrobe_photo_intake_path(batch)

      cards = Nokogiri::HTML5(response.body).css("article.garment-draft")
      expect(cards.size).to eq(2)
      expect(response.body).to include("Please double-check", "Add selected")

      add_labels = cards.map do |card|
        item_name = card["data-name"]
        expect(card.at_css("h4").text.squish).to eq(item_name)

        labels = card.css("label").map { _1.text.squish }
        expect(labels).to include("Add this item #{item_name}", "Name for #{item_name}", "Category for #{item_name}")

        draft_id = card["id"].delete_prefix("garment_draft_")
        %w[selected name category].each do |field|
          expect(card.css(%([name="drafts[#{draft_id}][#{field}]"]))).not_to be_empty
        end

        labels.find { _1.start_with?("Add this item ") }
      end

      expect(add_labels.uniq.size).to eq(2)
    end

    it "offers labeled color and formality fields, including a blank formality when none was detected" do
      batch = ready_batch
      flagged, blank = batch.garment_drafts.ordered
      flagged.update!(attrs: flagged.attrs.merge("formality" => "smart_casual", "needs_confirmation" => true))

      get wardrobe_photo_intake_path(batch)

      doc = Nokogiri::HTML5(response.body)
      [ flagged, blank.reload ].each do |draft|
        article = doc.at_css("#garment_draft_#{draft.id}")
        color_label = article.at_css("label[for='draft_#{draft.id}_color']")
        expect(color_label.text).to eq("Color")
        color = article.at_css("##{color_label["for"]}")
        expect(color["name"]).to eq("drafts[#{draft.id}][color_primary]")
        expect(color["value"]).to eq("blue")

        formality_label = article.at_css("label[for='draft_#{draft.id}_formality']")
        expect(formality_label.text).to eq("Formality")
        formality = article.at_css("##{formality_label["for"]}")
        expect(formality["name"]).to eq("drafts[#{draft.id}][formality]")
        expect(formality.at_css("option[selected]")["value"]).to eq(draft.attrs["formality"].to_s)
      end

      expect(doc.at_css("#garment_draft_#{flagged.id}").text).to include("Please double-check")
      blank_formality = doc.at_css("#draft_#{blank.id}_formality")
      expect(blank_formality.at_css("option[selected]").text).to eq("Unknown")
      expect(blank_formality.at_css("option[selected]")["value"]).to eq("")
      expect(blank_formality.css("option[selected]").map(&:text)).not_to include("Casual")
    end

    it "shows the error and Try again when failed" do
      batch = create(:intake_batch, :failed, user: user)
      get wardrobe_photo_intake_path(batch)
      expect(response.body).to include("We couldn&#39;t analyze that photo right now. Please try again.", "Try again")
    end

    it "returns 404 for another user's batch" do
      get wardrobe_photo_intake_path(ready_batch(owner: create(:user)))
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "commit (POST /wardrobe/intake_batches/:id/commit)" do
    it "adds the selected drafts as photo garments, with edits, and reports the count" do
      batch = ready_batch
      first, second = batch.garment_drafts.ordered
      post commit_wardrobe_intake_batch_path(batch), params: { drafts: {
        first.id => { selected: "1", name: "Cream Sweater", category: "top" },
        second.id => { selected: "0", name: "Item 1", category: "bottom" }
      } }

      expect(response).to redirect_to(wardrobe_path)
      expect(flash[:notice]).to eq("1 item added")
      expect(user.garments.pluck(:name, :source)).to eq([ [ "Cream Sweater", "photo" ] ])
      expect(first.reload).to be_committed
      expect(second.reload).to have_attributes(status: "ready", selected: false)
    end

    it "returns to the open Photo tab when onboarding is unfinished" do
      newcomer = create(:user, :new_user, onboarding_step: 2)
      sign_in newcomer
      batch = ready_batch(owner: newcomer)
      first, second = batch.garment_drafts.ordered

      post commit_wardrobe_intake_batch_path(batch), params: { drafts: {
        first.id => { selected: "1", name: "Cream Sweater", category: "top" },
        second.id => { selected: "0", name: "Item 1", category: "bottom" }
      } }

      expect(response).to redirect_to(onboarding_path(intake: "photo"))
      expect(flash[:notice]).to eq("1 item added")

      follow_redirect!
      doc = Nokogiri::HTML5(response.body)
      expect(response.body).to match(/<details\b[^>]*\sopen[\s>]/)
      expect(response.body).to include('data-shared--tabs-index-value="2"')
      expect(doc.at_css('button[data-tab="photo"]')["aria-selected"]).to eq("true")
      expect(doc.at_css('[data-shared--tabs-target="panel"][data-tab="photo"]')["hidden"]).to be_nil
      %w[search manual receipt].each do |tab|
        expect(doc.at_css(%([data-shared--tabs-target="panel"][data-tab="#{tab}"]))["hidden"]).not_to be_nil
      end
      expect(doc.at_css("#wardrobe_grid").text).to include("Cream Sweater")
    end

    it "never creates a garment twice when committed again" do
      batch = ready_batch
      2.times { post commit_wardrobe_intake_batch_path(batch) }
      expect(user.garments.count).to eq(2)
      expect(flash[:notice]).to eq("No new items to add.")
    end

    it "moves the draft image to the garment, so discarding the batch keeps it" do
      batch = ready_batch(drafts: 1)
      draft = batch.garment_drafts.first
      attach_image(draft)
      blob = draft.image.blob

      post commit_wardrobe_intake_batch_path(batch)
      garment = user.garments.last
      expect(garment.image.blob).to eq(blob)
      expect(garment.image_status).to eq("ready")
      expect(draft.reload.image).not_to be_attached

      perform_enqueued_jobs { delete wardrobe_intake_batch_path(batch) }
      expect(ActiveStorage::Blob.exists?(blob.id)).to be(true)
      expect(garment.reload.image.download).to be_present
    end

    it "gives a draft still generating its image a pending garment, remembered on the draft, with a delayed safety net" do
      batch = ready_batch(drafts: 1)
      draft = batch.garment_drafts.first
      draft.update!(status: "pending")
      freeze_time do
        expect { post commit_wardrobe_intake_batch_path(batch) }
          .to have_enqueued_job(Wardrobe::GenerateGarmentImageJob).at(10.minutes.from_now)
      end
      garment = user.garments.last
      expect(garment.image_status).to eq("pending")
      expect(draft.reload.attrs["garment_id"]).to eq(garment.id)
    end

    it "keeps the placeholder for a draft whose image failed" do
      batch = ready_batch(drafts: 1)
      batch.garment_drafts.first.update!(error: "Product image unavailable")
      post commit_wardrobe_intake_batch_path(batch)
      expect(user.garments.last.image_status).to eq("placeholder")
    end

    it "commits nothing and shows the error when an edited name is invalid" do
      batch = ready_batch
      post commit_wardrobe_intake_batch_path(batch), params: { drafts: { batch.garment_drafts.first.id => { name: "" } } }
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Name can&#39;t be blank")
      expect(user.garments).to be_empty
      expect(batch.garment_drafts.reload.map(&:status)).to all(eq("ready"))
    end

    it "saves a corrected color and formality on the garment and the committed draft" do
      batch = ready_batch(drafts: 1)
      draft = batch.garment_drafts.first
      post commit_wardrobe_intake_batch_path(batch), params: { drafts: {
        draft.id => { selected: "1", color_primary: "Light Gray", formality: "business" }
      } }

      expect(user.garments.sole).to have_attributes(color_primary: "light gray", formality: "business", source: "photo")
      expect(draft.reload.attrs).to include("color_primary" => "light gray", "formality" => "business")
    end

    it "clears color and formality when the review fields are blank" do
      batch = ready_batch(drafts: 1)
      draft = batch.garment_drafts.first
      draft.update!(attrs: draft.attrs.merge("color_primary" => "blue", "formality" => "casual"))
      post commit_wardrobe_intake_batch_path(batch), params: { drafts: {
        draft.id => { selected: "1", color_primary: "", formality: "" }
      } }

      expect(user.garments.sole).to have_attributes(color_primary: nil, formality: nil)
    end

    it "rolls the batch back when formality is not a known key" do
      batch = ready_batch
      post commit_wardrobe_intake_batch_path(batch), params: { drafts: {
        batch.garment_drafts.first.id => { formality: "fancy" }
      } }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(user.garments).to be_empty
      expect(batch.garment_drafts.reload.map(&:status)).to all(eq("ready"))
    end

    it "ignores edits for drafts of other batches" do
      other_draft = ready_batch(owner: create(:user), drafts: 1).garment_drafts.first
      post commit_wardrobe_intake_batch_path(ready_batch), params: { drafts: { other_draft.id => { name: "Hijacked" } } }
      expect(other_draft.reload.name).to eq("Item 0")
    end

    it "does not commit a batch that is still processing" do
      batch = create(:intake_batch, user: user, status: "processing")
      post commit_wardrobe_intake_batch_path(batch)
      expect(response).to redirect_to(wardrobe_photo_intake_path(batch))
      expect(user.garments).to be_empty
    end

    it "returns 404 for another user's batch" do
      batch = ready_batch(owner: create(:user))
      expect { post commit_wardrobe_intake_batch_path(batch) }.not_to change(Garment, :count)
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "discard (DELETE /wardrobe/intake_batches/:id)" do
    it "deletes the batch and its drafts" do
      batch = ready_batch
      expect { delete wardrobe_intake_batch_path(batch) }.to change(GarmentDraft, :count).by(-2)
      expect(IntakeBatch.exists?(batch.id)).to be(false)
      expect(response).to redirect_to(new_wardrobe_photo_intake_path)
    end

    it "returns 404 for another user's batch" do
      batch = ready_batch(owner: create(:user))
      delete wardrobe_intake_batch_path(batch)
      expect(response).to have_http_status(:not_found)
      expect(IntakeBatch.exists?(batch.id)).to be(true)
    end
  end

  describe "PATCH /wardrobe/drafts/:id" do
    it "updates selection, name and category" do
      draft = ready_batch.garment_drafts.first
      patch wardrobe_draft_path(draft), params: { draft: { selected: "0", name: " Blue  Jeans ", category: "bottom" } },
                                        headers: { "Accept" => "text/vnd.turbo-stream.html" }
      expect(draft.reload).to have_attributes(selected: false, name: "Blue Jeans", category: "bottom")
      expect(response.body).to include(%(target="garment_draft_#{draft.id}"))
    end

    it "updates color and formality" do
      draft = ready_batch.garment_drafts.first
      patch wardrobe_draft_path(draft), params: { draft: { color_primary: " Light Gray ", formality: "business" } }
      expect(draft.reload.attrs).to include("color_primary" => "light gray", "formality" => "business")
    end

    it "refuses a committed draft" do
      draft = ready_batch.garment_drafts.first
      draft.update!(status: "committed")
      patch wardrobe_draft_path(draft), params: { draft: { name: "Changed" } }
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it "returns 404 for another user's draft" do
      draft = ready_batch(owner: create(:user)).garment_drafts.first
      original_name = draft.name
      patch wardrobe_draft_path(draft), params: { draft: { name: "Hijacked" } }
      expect(response).to have_http_status(:not_found)
      expect(draft.reload.name).to eq(original_name)
    end
  end
end
