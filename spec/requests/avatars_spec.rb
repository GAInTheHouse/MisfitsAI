# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Avatar", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  it "rejects an empty upload when no face photos are saved" do
    expect { post avatar_path }.not_to have_enqueued_job(Avatars::GenerateAvatarJob)

    expect(response).to redirect_to(profile_path)
    expect(flash[:alert]).to eq("Uploaded file is empty")
    expect(user.profile.reload.avatar_status).not_to eq("pending")
  end

  it "renders the avatar frame for a Turbo frame request" do
    get avatar_path, headers: { "Turbo-Frame" => "profile_avatar" }

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('turbo-frame id="profile_avatar"', "Upload a selfie")
    expect(response.body).to include('data-shared--file-upload-mode-value="message"')
    expect(response.body).to include('data-shared--file-upload-target="status"')
  end

  it "enqueues a portrait from an uploaded selfie" do
    file = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")

    expect { post avatar_path, params: { selfie: file } }
      .to have_enqueued_job(Avatars::GenerateAvatarJob).with(user.profile.id)

    expect(response).to redirect_to(profile_path)
    expect(flash[:notice]).to eq("Generating your avatar…")
    expect(user.profile.reload.avatar_status).to eq("pending")
    expect(user.profile.pending_selfie).to be_attached
  end

  it "replaces the avatar section for a Turbo Stream upload" do
    file = Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/outfit.jpg"), "image/jpeg")

    post avatar_path, params: { selfie: file }, headers: { "Accept" => "text/vnd.turbo-stream.html" }

    expect(response.media_type).to eq("text/vnd.turbo-stream.html")
    expect(response.body).to include('action="replace" target="avatar_section"', "Generating your avatar")
  end

  it "generates from saved face photos without a new file" do
    user.profile.face_references.attach(
      io: File.open(Rails.root.join("spec/fixtures/files/outfit.jpg")),
      filename: "face.jpg", content_type: "image/jpeg"
    )

    expect { post avatar_path }.to have_enqueued_job(Avatars::GenerateAvatarJob).with(user.profile.id)

    expect(response).to redirect_to(profile_path)
    expect(user.profile.reload.avatar_status).to eq("pending")
    expect(user.profile.pending_selfie).not_to be_attached
    expect(user.profile.face_references).to be_attached
  end
end
