# frozen_string_literal: true

require "rails_helper"

RSpec.describe Wardrobe::ExtractLibraryJob do
  include ActiveJob::TestHelper

  let(:user) { create(:user, :onboarded) }
  let(:batch) do
    create(:intake_batch, user: user, kind: "library", status: "processing").tap do |library|
      library.source_photos.attach(io: File.open(Rails.root.join("spec/fixtures/files/outfit.jpg")), filename: "one.jpg", content_type: "image/jpeg")
      library.source_photos.attach(io: File.open(Rails.root.join("spec/fixtures/files/garment.jpg")), filename: "two.jpg", content_type: "image/jpeg")
    end
  end

  before do
    user.profile.face_references.attach(
      io: File.open(Rails.root.join("spec/fixtures/files/outfit.jpg")), filename: "face.jpg", content_type: "image/jpeg"
    )
  end

  def extraction_calls = Ai::Client::Fake.calls.select { _1[:kind] == "garment_extraction" }

  def run
    perform_enqueued_jobs(only: described_class) { described_class.perform_later(batch.id) }
    batch.reload
  end

  it "sends the face photo plus each picture and keeps one draft per garment" do
    expect { run }.to have_enqueued_job(Wardrobe::GenerateDraftImageJob).exactly(2).times

    expect(batch).to have_attributes(status: "ready", error: nil)
    expect(batch.garment_drafts.ordered.map(&:name)).to eq([ "Crewneck Sweater", "Straight Jeans" ])
    expect(batch.extracted_text_preview).to include("Checked 2 of 2 photos")
    expect(extraction_calls.size).to eq(2)
    expect(extraction_calls).to all(include(images_in: 2, user_id: user.id))
    expect(extraction_calls.first[:prompt]).to include("confirmed photos of one person's face")
    expect(extraction_calls.first[:prompt]).to include("You are a fashion-vision parser.")
    expect(batch.garment_drafts.map { _1.attrs["source_blob_id"] }.uniq.size).to eq(1)
  end

  it "does not draft a garment the user already owns" do
    create(:garment, user: user, name: "Crewneck Sweater", category: "top", color_primary: "cream")

    run

    expect(batch.garment_drafts.map(&:name)).to eq([ "Straight Jeans" ])
  end

  it "fails when the user has no face photo" do
    user.profile.face_references.purge

    run

    expect(batch).to have_attributes(status: "failed", error: described_class::NO_FACE)
    expect(batch.garment_drafts).to be_empty
    expect(extraction_calls).to be_empty
  end

  it "fails when none of the photos show clothes the user is wearing" do
    Ai::Client::Fake.stub(:garment_extraction, { "items" => [] })

    run

    expect(batch).to have_attributes(status: "failed", error: described_class::NO_GARMENTS)
  end
end
