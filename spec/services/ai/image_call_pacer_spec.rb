# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::ImageCallPacer do
  include ActiveSupport::Testing::TimeHelpers

  it "waits nothing when no image call has been made" do
    with_env("IMAGE_GEN_SPACING_SEC" => "35") do
      expect(described_class.wait_remaining).to eq(0)
    end
  end

  it "returns the seconds left after a recent image call" do
    freeze_time do
      create(:ai_call, kind: "avatar_portrait", created_at: 10.seconds.ago)
      with_env("IMAGE_GEN_SPACING_SEC" => "35") do
        expect(described_class.wait_remaining).to eq(25)
      end
    end
  end

  it "ignores calls that are not image generation" do
    create(:ai_call, kind: "outfit_explanation", created_at: Time.current)
    with_env("IMAGE_GEN_SPACING_SEC" => "35") do
      expect(described_class.wait_remaining).to eq(0)
    end
  end

  it "waits nothing once the interval has passed" do
    freeze_time do
      create(:ai_call, kind: "garment_image", created_at: 36.seconds.ago)
      with_env("IMAGE_GEN_SPACING_SEC" => "35") do
        expect(described_class.wait_remaining).to eq(0)
      end
    end
  end

  it "waits nothing when spacing is turned off" do
    create(:ai_call, kind: "garment_image", created_at: Time.current)
    with_env("IMAGE_GEN_SPACING_SEC" => "0") do
      expect(described_class.wait_remaining).to eq(0)
    end
  end
end
