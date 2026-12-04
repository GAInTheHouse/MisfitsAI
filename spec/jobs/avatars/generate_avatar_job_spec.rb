# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avatars::GenerateAvatarJob, type: :job do
  let(:profile) { create(:user, :onboarded).profile }

  def jpeg(name = "outfit.jpg")
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/#{name}"), "image/jpeg")
  end

  it "deletes the pending selfie and keeps the saved face photos" do
    profile.face_references.attach(jpeg)
    profile.pending_selfie.attach(jpeg("garment.jpg"))
    profile.update!(avatar_status: "pending")

    described_class.perform_now(profile.id)

    profile.reload
    expect(profile.pending_selfie).not_to be_attached
    expect(profile.face_references).to be_attached
    expect(profile.avatar).to be_attached
    expect(profile.avatar_status).to eq("ready")
  end
end
