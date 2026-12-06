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

  it "sends every saved face photo into the portrait call" do
    4.times do
      profile.face_references.attach(
        io: File.open(Rails.root.join("spec/fixtures/files/outfit.jpg")),
        filename: "face.jpg", content_type: "image/jpeg"
      )
    end
    profile.update!(avatar_status: "pending")

    described_class.perform_now(profile.id)

    portrait = Ai::Client::Fake.calls.sole
    expect(portrait).to include(kind: "avatar_portrait", images_in: 4)
    expect(portrait[:images].size).to eq(4)
    expect(portrait[:prompt]).to include("The attached photos are the same person")
    expect(Ai::Client::Fake.calls.map { _1[:kind] }).not_to include("selfie_description")
    profile.reload
    expect(profile.face_references.attachments.count).to eq(4)
    expect(profile.avatar_status).to eq("ready")
    expect(profile.avatar).to be_attached
  end

  it "sends the uploaded selfie into the portrait call and deletes it" do
    profile.pending_selfie.attach(jpeg)
    profile.update!(avatar_status: "pending")

    described_class.perform_now(profile.id)

    portrait = Ai::Client::Fake.calls.sole
    expect(portrait).to include(kind: "avatar_portrait", images_in: 1)
    expect(portrait[:images].size).to eq(1)
    profile.reload
    expect(profile.pending_selfie).not_to be_attached
    expect(profile.avatar_status).to eq("ready")
  end

  it "describes the photo in text when the portrait model cannot take images" do
    profile.pending_selfie.attach(jpeg)
    profile.update!(avatar_status: "pending")

    with_env("AVATAR_IMAGE_MODEL" => "imagen-4.0-fast-generate-001") do
      described_class.perform_now(profile.id)
    end

    kinds = Ai::Client::Fake.calls.map { _1[:kind] }
    expect(kinds).to eq(%w[selfie_description avatar_portrait])
    expect(Ai::Client::Fake.calls.last).not_to have_key(:images)
    profile.reload
    expect(profile.pending_selfie).not_to be_attached
  end
end
