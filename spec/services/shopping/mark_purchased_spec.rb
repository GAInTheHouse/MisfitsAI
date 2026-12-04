# frozen_string_literal: true

require "rails_helper"

RSpec.describe Shopping::MarkPurchased do
  let(:user) { User.create!(email: "purchase-#{SecureRandom.hex(4)}@example.com", password: "password123") }
  let(:recommendation) do
    user.purchase_recommendations.create!(
      gap_key: "white_sneakers",
      title: "Clean White Leather Sneakers",
      category: "shoes",
      sub_category: "sneakers",
      color_primary: "white",
      formality: "casual",
      seasonality: "all_season",
      options: [
        {
          "brand" => "Veja",
          "name" => "Campo Leather Sneaker",
          "price_cents" => 17500,
          "color" => "white",
          "url" => "https://www.veja-store.com/en_us/search?q=campo+white"
        }
      ]
    )
  end

  it "adds the garment to the wardrobe, marks purchased, and tracks the event" do
    garment = described_class.call(user: user, recommendation: recommendation, option_index: 0)

    expect(garment).to be_persisted
    expect(garment.source).to eq("recommendation")
    expect(garment.brand).to eq("Veja")
    expect(recommendation.reload).to be_purchased
    expect(recommendation.purchased_garment).to eq(garment)
    expect(recommendation.events.where(event_type: "add_to_wardrobe").count).to eq(1)
  end
end
