# frozen_string_literal: true

require "rails_helper"

RSpec.describe Ai::Client do
  describe "interface" do
    let(:client) { described_class.new }

    it "requires a subclass to implement every generation method" do
      expect { client.generate_json(kind: :x, prompt: "p", schema: {}) }.to raise_error(NotImplementedError)
      expect { client.generate_text(kind: :x, prompt: "p") }.to raise_error(NotImplementedError)
      expect { client.grounded_text(kind: :x, prompt: "p", facts: []) }.to raise_error(NotImplementedError)
      expect { client.generate_image(kind: :x, prompt: "p") }.to raise_error(NotImplementedError)
      expect { client.generate_image_with_subject(kind: :x, prompt: "p", subject: "s") }.to raise_error(NotImplementedError)
      expect { client.generate_image_multimodal(kind: :x, prompt: "p", images: []) }.to raise_error(NotImplementedError)
      expect { client.rank(kind: :x, query: "q", records: []) }.to raise_error(NotImplementedError)
    end

    it "times a guarded call and re-raises AI errors" do
      subclass = Class.new(described_class) do
        def guarded
          with_guards(kind: :garment_extraction, user: nil) { :ok }
        end

        def guarded_error
          with_guards(kind: :garment_extraction, user: nil) { raise Ai::Error, "boom" }
        end
      end
      adapter = subclass.new

      result, latency_ms = adapter.guarded
      expect(result).to eq(:ok)
      expect(latency_ms).to be_a(Integer)
      expect { adapter.guarded_error }.to raise_error(Ai::Error, "boom")
    end
  end

  describe "quota guards" do
    let(:user) { create(:user) }
    let(:client) { Ai::Client::Fake.new }

    it "raises DisabledError when image generation is off" do
      ENV["AI_IMAGE_GEN_ENABLED"] = "false"
      expect {
        client.generate_image(kind: :garment_image, prompt: "x", user: user)
      }.to raise_error(Ai::DisabledError)
    ensure
      ENV.delete("AI_IMAGE_GEN_ENABLED")
    end

    it "raises QuotaExceededError when daily image cap is hit" do
      create_list(:ai_call, 40, user: user, images_out: 1, created_at: Time.current)
      expect {
        client.generate_image(kind: :garment_image, prompt: "x", user: user)
      }.to raise_error(Ai::QuotaExceededError)
    end
  end
end
