# frozen_string_literal: true

require "rails_helper"

RSpec.describe Shopping::GapAnalyzer do
  let(:user) { User.create!(email: "gap-#{SecureRandom.hex(4)}@example.com", password: "password123") }

  it "returns up to MAX_RECOMMENDATIONS scored gaps for an empty wardrobe" do
    gaps = described_class.call(user: user)

    expect(gaps.size).to eq(described_class::MAX_RECOMMENDATIONS)
    expect(gaps.map { |g| g[:impact_score] }).to eq(gaps.map { |g| g[:impact_score] }.sort.reverse)
  end

  it "excludes gaps already satisfied by existing garments" do
    user.garments.create!(
      name: "Black Wool Blazer",
      category: "outerwear",
      color_primary: "black",
      formality: "business",
      source: "manual"
    )

    gap_keys = described_class.call(user: user).map { |g| g[:item][:gap_key] }

    expect(gap_keys).not_to include("black_blazer")
  end
end
