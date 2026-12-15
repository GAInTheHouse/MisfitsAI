# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avatars::OutfitPreviewJob, type: :job do
  let(:user) { create(:user, :onboarded) }
  let(:plan) { create(:week_plan, user:) }
  let(:top) { create(:garment, :top, :with_image, user:) }
  let(:bottom) { create(:garment, :bottom, :with_image, user:) }
  let!(:rec) do
    create(:outfit_recommendation, week_plan: plan, top:, bottom:, preview_status: "pending")
  end

  before do
    user.profile.avatar.attach(
      io: File.open(Rails.root.join("spec/fixtures/files/garment.jpg")),
      filename: "avatar.jpg",
      content_type: "image/jpeg"
    )
  end

  it "builds a collage preview when AI image generation is disabled" do
    ClimateControl.modify AI_IMAGE_GEN_ENABLED: "false" do
      described_class.perform_now(rec.id)
    end

    rec.reload
    expect(rec.preview_status).to eq("ready")
    expect(rec.preview_strategy).to eq("collage")
    expect(rec.preview_image).to be_attached
  end

  it "stores an Imagen subject preview when image generation succeeds" do
    described_class.perform_now(rec.id)

    rec.reload
    expect(rec.preview_status).to eq("ready")
    expect(rec.preview_strategy).to eq("imagen_subject")
    expect(rec.preview_image).to be_attached
    subject_call = Ai::Client::Fake.calls.find { _1[:kind] == "outfit_preview_subject" }
    expect(subject_call[:prompt]).to include(top.name)
  end

  it "falls through to a Gemini image when the subject call fails" do
    Ai::Client::Fake.stub(:outfit_preview_subject, Ai::Error.new("subject failed"))

    described_class.perform_now(rec.id)

    rec.reload
    expect(rec.preview_strategy).to eq("gemini_image")
    gemini_call = Ai::Client::Fake.calls.find { _1[:kind] == "outfit_preview_gemini" }
    expect(gemini_call[:prompt]).to include(top.name, "2 image")
  end

  it "builds a collage when both image calls fail" do
    Ai::Client::Fake.stub(:outfit_preview_subject, Ai::Error.new("subject failed"))
    Ai::Client::Fake.stub(:outfit_preview_gemini, Ai::Error.new("gemini failed"))

    described_class.perform_now(rec.id)

    expect(rec.reload.preview_strategy).to eq("collage")
  end

  it "does not invent a complete outfit when no garments are assigned" do
    empty = create(:outfit_recommendation, week_plan: plan, event_type: "casual", segment_index: 1)

    described_class.perform_now(empty.id)

    prompt = Ai::Client::Fake.calls.find { _1[:kind] == "outfit_preview_subject" }.fetch(:prompt)
    expect(prompt).to include("no garments from the wardrobe")
    expect(prompt).to include("Do not add footwear")
    expect(prompt).not_to include("a complete outfit")
    expect(empty.reload.preview_strategy).to eq("imagen_subject")
  end

  it "tells Imagen and Gemini to wear only wardrobe garments and not to add footwear" do
    Ai::Client::Fake.stub(:outfit_preview_subject, Ai::Error.new("subject failed"))

    described_class.perform_now(rec.id)

    kinds = %w[outfit_preview_subject outfit_preview_gemini]
    prompts = Ai::Client::Fake.calls.filter_map { _1[:prompt] if kinds.include?(_1[:kind]) }
    expect(prompts.size).to eq(2)
    prompts.each do |prompt|
      expect(prompt).to include(top.name, bottom.name)
      expect(prompt).to include("only the listed items")
      expect(prompt).to include("must not add shoes, bags, layers, or other clothing")
      expect(prompt).to include("No shoes are in the outfit")
      expect(prompt).to include("Do not add footwear")
      expect(prompt).not_to include("a complete outfit")
    end
  end

  it "marks the preview failed and re-raises when building it errors" do
    allow(Avatars::OutfitCollage).to receive(:build).and_raise(StandardError, "collage failed")

    ClimateControl.modify(AI_IMAGE_GEN_ENABLED: "false") do
      expect { described_class.perform_now(rec.id) }.to raise_error(StandardError, "collage failed")
    end

    expect(rec.reload.preview_status).to eq("failed")
  end

  it "reuses a ready preview when the cache key still matches" do
    allow(Avatars::OutfitCollage).to receive(:build).and_call_original

    ClimateControl.modify AI_IMAGE_GEN_ENABLED: "false" do
      described_class.perform_now(rec.id)
      described_class.perform_now(rec.id)
    end

    expect(Avatars::OutfitCollage).to have_received(:build).once
    expect(rec.reload.preview_strategy).to eq("collage")
  end
end
