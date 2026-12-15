# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avatars::GenerateAvatarJob, type: :job do
  let(:profile) { create(:user, :onboarded).profile }

  def jpeg(name = "outfit.jpg")
    Rack::Test::UploadedFile.new(Rails.root.join("spec/fixtures/files/#{name}"), "image/jpeg")
  end

  it "draws from the profile description when no photo is attached" do
    profile.update!(avatar_status: "pending")

    described_class.perform_now(profile.id)

    portrait = Ai::Client::Fake.calls.sole
    expect(portrait).to include(kind: "avatar_portrait", images_in: 0)
    expect(profile.reload.avatar_status).to eq("ready")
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

  it "broadcasts the ready avatar and each outfit card without generating again" do
    profile.avatar.attach(jpeg)
    profile.update!(avatar_status: "ready")
    plan = create(:week_plan, user: profile.user)
    rec = create(:outfit_recommendation, week_plan: plan, top: create(:garment, :top, user: profile.user))
    allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)

    described_class.perform_now(profile.id)

    expect(Ai::Client::Fake.calls).to be_empty
    expect(Turbo::StreamsChannel).to have_received(:broadcast_replace_to).with(
      [ profile.user, :avatar ], hash_including(target: "avatar_section")
    )
    expect(Turbo::StreamsChannel).to have_received(:broadcast_replace_to).with(
      [ profile.user, :planner ],
      hash_including(target: ActionView::RecordIdentifier.dom_id(rec), partial: "outfits/day_card")
    )
  end

  it "still draws an avatar when the written description fails" do
    profile.pending_selfie.attach(jpeg)
    profile.update!(avatar_status: "pending")
    Ai::Client::Fake.stub(:selfie_description, StandardError.new("vision down"))

    with_env("AVATAR_IMAGE_MODEL" => "imagen-4.0-fast-generate-001") do
      described_class.perform_now(profile.id)
    end

    expect(profile.reload.avatar_status).to eq("ready")
    expect(profile.avatar).to be_attached
    expect(Ai::Client::Fake.calls.map { _1[:kind] }).to include("selfie_description", "avatar_portrait")
  end

  it "skips a face photo that is not an image" do
    profile.face_references.attach(
      io: File.open(Rails.root.join("spec/fixtures/files/not_an_image.txt")),
      filename: "notes.txt", content_type: "text/plain"
    )
    profile.update!(avatar_status: "pending")

    described_class.perform_now(profile.id)

    portrait = Ai::Client::Fake.calls.find { _1[:kind] == "avatar_portrait" }
    expect(portrait).to include(images_in: 0)
    expect(profile.reload.avatar).to be_attached
    expect(profile.face_references).to be_attached
  end

  it "keeps the avatar when purging the selfie fails" do
    profile.pending_selfie.attach(jpeg)
    profile.update!(avatar_status: "pending")
    allow_any_instance_of(ActiveStorage::Attached::One).to receive(:purge).and_raise(StandardError, "disk")
    allow(Rails.logger).to receive(:warn)

    described_class.perform_now(profile.id)

    expect(profile.reload.avatar_status).to eq("ready")
    expect(Rails.logger).to have_received(:warn).with(/selfie purge failed: StandardError/)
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

  it "keeps the pending selfie when the portrait waits for the image spacing" do
    profile.pending_selfie.attach(jpeg)
    profile.update!(avatar_status: "pending")
    create(:ai_call, kind: "garment_image", created_at: Time.current)

    with_env("IMAGE_GEN_SPACING_SEC" => "35") do
      expect { described_class.perform_now(profile.id) }.to have_enqueued_job(described_class).with(profile.id)
    end

    expect(Ai::Client::Fake.calls).to be_empty
    profile.reload
    expect(profile.pending_selfie).to be_attached
    expect(profile.avatar_status).to eq("pending")
  end
end
