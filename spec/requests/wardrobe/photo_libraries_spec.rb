# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Photo library import", type: :request do
  include ActiveJob::TestHelper

  let(:user) { create(:user, :onboarded) }
  let(:photo) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg") }
  let(:other) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/garment.jpg"), "image/jpeg") }

  before do
    sign_in user
    user.profile.face_references.attach(
      Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")
    )
  end

  it "accepts a library upload before onboarding is finished" do
    newcomer = create(:user, :new_user, onboarding_step: 2)
    sign_in newcomer
    newcomer.profile.face_references.attach(
      Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")
    )

    with_env("FEATURE_ONBOARDING" => "true") do
      expect { post wardrobe_photo_libraries_path, params: { photos: [ photo, other ] } }
        .to change(newcomer.intake_batches, :count).by(1)
    end

    batch = newcomer.intake_batches.last
    expect(response).to redirect_to(wardrobe_photo_library_path(batch))
    expect(batch.source_photos.count).to eq(2)
  end

  it "stores the photos on one library batch and queues analysis" do
    expect { post wardrobe_photo_libraries_path, params: { photos: [ photo, other ] } }
      .to change(user.intake_batches, :count).by(1).and have_enqueued_job(Wardrobe::ExtractLibraryJob)

    batch = user.intake_batches.last
    expect(batch).to have_attributes(kind: "library", status: "processing")
    expect(batch.source_photos.count).to eq(2)
    expect(response).to redirect_to(wardrobe_photo_library_path(batch))
  end

  it "explains a missing upload under Photos of you wearing clothes" do
    post wardrobe_photo_libraries_path

    expect(response).to have_http_status(:unprocessable_content)
    document = Nokogiri::HTML5(response.body)
    alert = document.at_css("#library_photos_error")
    expect(alert.text).to include("Choose photos to upload")
    expect(alert.previous_element["id"]).to eq("library_photos")
    expect(document.at_css("#library_photos")["aria-invalid"]).to eq("true")
    expect(document.at_css("#library_photos")["aria-describedby"]).to include("library_photos_error", "library_photos_hint")
    expect(document.at_css("#outfit_photo_error")).to be_nil
    expect(document.at_css("input[name='photo[]']")["aria-invalid"]).to be_nil
    expect(user.intake_batches).to be_empty
  end

  it "refuses the import until the user has saved a face photo" do
    user.profile.face_references.purge

    expect { post wardrobe_photo_libraries_path, params: { photos: [ photo ] } }
      .not_to change(IntakeBatch, :count)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Add a few clear photos of your face")
  end

  it "rejects a file that is not an image" do
    bad = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/not_an_image.txt"), "text/plain")

    post wardrobe_photo_libraries_path, params: { photos: [ bad ] }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include("Please upload a JPEG, PNG, WebP or HEIC image")
    expect(user.intake_batches).to be_empty
  end

  it "adds the detected clothes with the pictures already generated" do
    batch = create(:intake_batch, user: user, kind: "library", status: "ready")
    draft = create(:garment_draft, :ready, intake_batch: batch,
                   attrs: { "name" => "Striped T Shirt", "category" => "top" })
    draft.image.attach(io: File.open(Rails.root.join("spec/fixtures/files/garment.jpg")), filename: "shirt.jpg",
                       content_type: "image/jpeg")
    blob = draft.image.blob

    post commit_wardrobe_intake_batch_path(batch)

    expect(response).to redirect_to(wardrobe_path)
    garment = user.garments.find_by!(name: "Striped T Shirt")
    expect(garment).to have_attributes(source: "photo", image_status: "ready")
    expect(garment.image.blob).to eq(blob)
    expect(draft.reload).to be_committed
    expect(draft.image).not_to be_attached
  end

  it "returns an unfinished closet to the Photo tab after a library import" do
    newcomer = create(:user, :new_user, onboarding_step: 2)
    sign_in newcomer
    batch = create(:intake_batch, user: newcomer, kind: "library", status: "ready")
    create(:garment_draft, :ready, intake_batch: batch,
           attrs: { "name" => "Striped T Shirt", "category" => "top" })

    post commit_wardrobe_intake_batch_path(batch)

    expect(response).to redirect_to(onboarding_path(intake: "photo"))
    expect(flash[:notice]).to eq("1 item added")
  end

  it "does not show another user's library" do
    batch = create(:intake_batch, user: create(:user, :onboarded), kind: "library", status: "processing")

    get wardrobe_photo_library_path(batch)

    expect(response).to have_http_status(:not_found)
  end
end
