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
