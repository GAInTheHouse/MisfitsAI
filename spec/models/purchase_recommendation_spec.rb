# frozen_string_literal: true

require "rails_helper"

RSpec.describe PurchaseRecommendation, type: :model do
  let(:user) { User.create!(email: "pr-model-#{SecureRandom.hex(4)}@example.com", password: "password123") }

  describe "#option_at" do
    let(:recommendation) do
      user.purchase_recommendations.create!(
        gap_key: "black_blazer",
        title: "Structured Black Blazer",
        category: "outerwear",
        options: [
          { "brand" => "Everlane", "name" => "Wool Blazer", "url" => "https://example.com/1" },
          { "brand" => "Uniqlo", "name" => "Tailored Jacket", "url" => "https://example.com/2" }
        ]
      )
    end

    it "returns the option at a valid index" do
      expect(recommendation.option_at(1)["brand"]).to eq("Uniqlo")
      expect(recommendation.option_at("0")["brand"]).to eq("Everlane")
    end

    it "returns nil for invalid or negative indices" do
      expect(recommendation.option_at(-1)).to be_nil
      expect(recommendation.option_at(99)).to be_nil
      expect(recommendation.option_at("abc")).to be_nil
    end
  end
end
