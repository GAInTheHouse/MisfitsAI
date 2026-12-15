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
    allow(Wardrobe::PhotoIntake::ImagePreparer).to receive(:call).and_call_original
    expect { run }.to have_enqueued_job(Wardrobe::GenerateDraftImageJob).exactly(2).times

    expect(batch).to have_attributes(status: "ready", error: nil)
    expect(batch.garment_drafts.ordered.map(&:name)).to eq([ "Crewneck Sweater", "Straight Jeans" ])
    expect(batch.extracted_text_preview).to eq("Checked 2 of 2 photos. Found 2 garments.")
    expect(batch.extracted_text_preview).not_to include("had no clothes")
    expect(extraction_calls.size).to eq(2)
    expect(extraction_calls).to all(include(images_in: 2, user_id: user.id))
    expect(extraction_calls.first[:prompt]).to include("confirmed photos of one person's face")
    expect(extraction_calls.first[:prompt]).to include("You are a fashion-vision parser.")
    expect(Wardrobe::PhotoIntake::ImagePreparer).to have_received(:call).with(anything, max_side: 768).at_least(:once)
    expect(Wardrobe::PhotoIntake::ImagePreparer).to have_received(:call).with(anything, max_side: 1024).at_least(:once)
    expect(batch.garment_drafts.map { _1.attrs["source_blob_id"] }.uniq.size).to eq(1)
  end

  it "does not draft a garment the user already owns" do
    create(:garment, user: user, name: "Crewneck Sweater", category: "top", color_primary: "cream")

    run

    expect(batch.garment_drafts.map(&:name)).to eq([ "Straight Jeans" ])
    expect(batch.extracted_text_preview).to eq("Checked 2 of 2 photos. Found 1 garment.")
  end

  it "notes a photo that had no clothes the user was wearing" do
    responses = Queue.new
    responses << { "items" => [] }
    responses << JSON.parse(File.read(Rails.root.join("spec/fixtures/ai/garment_extraction.json")))
    mutex = Mutex.new
    Ai::Client::Fake.stub(:garment_extraction, -> { mutex.synchronize { responses.pop } })

    run

    expect(batch.garment_drafts.ordered.map(&:name)).to eq([ "Crewneck Sweater", "Straight Jeans" ])
    expect(batch.extracted_text_preview).to eq(
      "Checked 2 of 2 photos. Found 2 garments. 1 had no clothes you were wearing."
    )
  end

  it "fails when the user has no face photo" do
    user.profile.face_references.purge

    run

    expect(batch).to have_attributes(status: "failed", error: described_class::NO_FACE)
    expect(batch.garment_drafts).to be_empty
    expect(extraction_calls).to be_empty
  end

  describe "overlapping calls" do
    self.use_transactional_tests = false

    after do
      AiCall.where(user_id: user.id).delete_all
      # Destroying the user only schedules attachment deletion. Run that now, or the face photo and the
      # two library photos stay in the database for later examples that expect no stored files.
      user.destroy
      perform_enqueued_jobs(only: ActiveStorage::PurgeJob)
      clear_enqueued_jobs
    end

    it "reads the photos in overlapping calls and records progress before it is ready" do
      in_flight = 0
      peak = 0
      gate = Mutex.new
      previews = []
      allow_any_instance_of(IntakeBatch).to receive(:update!).and_wrap_original do |method, *args, **kwargs|
        payload = args.first.is_a?(Hash) ? args.first.merge(kwargs) : kwargs
        previews << (payload[:extracted_text_preview] || payload["extracted_text_preview"])
        method.call(*args, **kwargs)
      end
      Ai::Client::Fake.stub(:garment_extraction, lambda {
        gate.synchronize { in_flight += 1; peak = [ peak, in_flight ].max }
        sleep 0.15
        gate.synchronize { in_flight -= 1 }
        JSON.parse(File.read(Rails.root.join("spec/fixtures/ai/garment_extraction.json")))
      })

      run

      expect(peak).to be >= 2
      expect(previews).to include("Checked 1 of 2")
      expect(batch).to have_attributes(status: "ready")
      expect(batch.extracted_text_preview).to eq("Checked 2 of 2 photos. Found 2 garments.")
    end
  end

  it "fails when none of the photos show clothes the user is wearing" do
    Ai::Client::Fake.stub(:garment_extraction, { "items" => [] })

    run

    expect(batch).to have_attributes(status: "failed", error: described_class::NO_GARMENTS)
    expect(batch.extracted_text_preview.to_s).not_to include("Found")
    expect(batch.extracted_text_preview.to_s).not_to include("had no clothes")
  end
end
