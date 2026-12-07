# frozen_string_literal: true

require "rails_helper"

RSpec.describe Shopping::RecommendationBuilder do
  let(:user) { User.create!(email: "builder-#{SecureRandom.hex(4)}@example.com", password: "password123") }

  it "creates active recommendations and preserves dismissed ones" do
    dismissed = user.purchase_recommendations.create!(
      gap_key: "black_blazer",
      title: "Structured Black Blazer",
      category: "outerwear",
      status: "dismissed",
      dismissed_at: Time.current
    )

    recs = described_class.call(user: user)

    expect(recs).not_to be_empty
    expect(recs.map(&:gap_key)).not_to include("black_blazer")
    expect(dismissed.reload.status).to eq("dismissed")
  end
end
