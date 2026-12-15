# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Face references", type: :request do
  let(:user) { create(:user, :onboarded) }
  let(:photo) { Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg") }

  before { sign_in user }

  it "names the file input so every selected photo is submitted" do
    get profile_path

    expect(response.body).to include('id="face_reference_photos"')
    expect(response.body).to include('name="photos[]"')
    expect(response.body).to include('data-shared--file-upload-mode-value="message"')
    expect(response.body).to include('data-shared--file-upload-target="status"')
  end

  it "saves a photo and shows it on the profile" do
    post face_references_path, params: { photos: [ photo ] }

    expect(response).to redirect_to(profile_path)
    follow_redirect!
    expect(response.body).to include("Added 1 photo of your face.")
    expect(response.body).to include("Photo of your face")
    expect(user.profile.face_references.attachments.count).to eq(1)
  end

  it "rejects a file that is not an image" do
    bad = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/not_an_image.txt"), "text/plain")
    post face_references_path, params: { photos: [ bad ] }

    expect(response).to redirect_to(profile_path)
    follow_redirect!
    expect(response.body).to include("Please upload a JPEG, PNG, WebP or HEIC image")
    expect(user.profile.face_references).not_to be_attached
  end

  it "removes one saved photo" do
    post face_references_path, params: { photos: [ photo ] }
    attachment = user.profile.face_references.attachments.sole

    delete face_reference_path(attachment)

    expect(response).to redirect_to(profile_path)
    follow_redirect!
    expect(response.body).to include("Removed that photo.")
    expect(user.profile.reload.face_references).not_to be_attached
  end

  it "lets someone still in onboarding save a face photo" do
    newcomer = create(:user, :new_user)
    sign_in newcomer

    with_env("FEATURE_ONBOARDING" => "true") do
      post face_references_path, params: {
        photos: [ Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/garment.jpg"), "image/jpeg") ]
      }
    end

    expect(response).to redirect_to(profile_path)
    expect(newcomer.profile.face_references).to be_attached
  end

  def face_photo
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")
  end

  it "starts the portrait when photos are saved" do
    with_env("FEATURE_AVATAR" => "true") do
      expect { post face_references_path, params: { photos: [ face_photo ] } }
        .to have_enqueued_job(Avatars::GenerateAvatarJob).with(user.profile.id).once
    end

    expect(user.profile.reload.avatar_status).to eq("pending")
  end

  it "does not start a second portrait while one is already pending" do
    user.profile.update!(avatar_status: "pending")

    with_env("FEATURE_AVATAR" => "true") do
      expect { post face_references_path, params: { photos: [ face_photo ] } }
        .not_to have_enqueued_job(Avatars::GenerateAvatarJob)
    end

    expect(user.profile.reload.avatar_status).to eq("pending")
    expect(user.profile.face_references).to be_attached
  end

  it "starts another portrait when more photos are saved after one is ready" do
    user.profile.update!(avatar_status: "ready")

    with_env("FEATURE_AVATAR" => "true") do
      expect { post face_references_path, params: { photos: [ face_photo ] } }
        .to have_enqueued_job(Avatars::GenerateAvatarJob).with(user.profile.id).once
    end

    expect(user.profile.reload.avatar_status).to eq("pending")
  end

  it "starts again after a failed portrait" do
    user.profile.update!(avatar_status: "failed", avatar_error: "Avatar generation failed. Please try another photo.")

    with_env("FEATURE_AVATAR" => "true") do
      expect { post face_references_path, params: { photos: [ face_photo ] } }
        .to have_enqueued_job(Avatars::GenerateAvatarJob).once
    end

    expect(user.profile.reload).to have_attributes(avatar_status: "pending", avatar_error: nil)
  end

  it "does not start a portrait when the avatar feature is off" do
    with_env("FEATURE_AVATAR" => "false") do
      expect { post face_references_path, params: { photos: [ face_photo ] } }
        .not_to have_enqueued_job(Avatars::GenerateAvatarJob)
    end

    expect(user.profile.reload.avatar_status).to eq("none")
    expect(user.profile.face_references).to be_attached
  end

  it "does not start a portrait when the upload is rejected" do
    bad = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/not_an_image.txt"), "text/plain")

    with_env("FEATURE_AVATAR" => "true") do
      expect { post face_references_path, params: { photos: [ bad ] } }
        .not_to have_enqueued_job(Avatars::GenerateAvatarJob)
    end

    expect(user.profile.reload.avatar_status).to eq("none")
  end
end
