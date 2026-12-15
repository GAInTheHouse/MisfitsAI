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
    expect(response.body).to include('alt="Photo 1 of 1 of your face"')
    expect(response.body).to include("Remove photo 1 of 1")
    expect(face_photo_button_labels).to eq([ "Remove photo 1 of 1" ])
    expect(face_reference_submit_labels).not_to include("Remove")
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

  it "names each of four saved photos by its position" do
    4.times do |index|
      user.profile.face_references.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/outfit.jpg")),
        filename: "face-#{index}.jpg", content_type: "image/jpeg"
      )
    end

    get profile_path

    ordered = user.profile.face_references.attachments.order(:id)
    expect(face_photo_button_labels).to eq([
      "Remove photo 1 of 4",
      "Remove photo 2 of 4",
      "Remove photo 3 of 4",
      "Remove photo 4 of 4"
    ])
    expect(face_photo_alts).to eq([
      "Photo 1 of 4 of your face",
      "Photo 2 of 4 of your face",
      "Photo 3 of 4 of your face",
      "Photo 4 of 4 of your face"
    ])
    expect(face_photo_remove_actions).to eq(ordered.map { |attachment| face_reference_path(attachment) })
    expect(face_reference_submit_labels).to eq(face_photo_button_labels)
    expect(face_reference_submit_labels).not_to include("Remove")
  end

  def face_photo
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")
  end

  def face_references_html
    Nokogiri::HTML(response.body)
  end

  def face_reference_submit_labels
    face_references_html.css("#face_references button, #face_references input[type='submit']").map do |node|
      (node.name == "input" ? node["value"] : node.text).to_s.strip
    end
  end

  def face_photo_button_labels
    face_reference_submit_labels.grep(/\ARemove photo /)
  end

  def face_photo_alts
    face_references_html.css("#face_references img[data-face-reference]").map { _1["alt"] }
  end

  def face_photo_remove_actions
    face_references_html.css("#face_references form").filter_map do |form|
      form["action"] if form.at_css("button")&.text&.strip&.start_with?("Remove photo")
    end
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
