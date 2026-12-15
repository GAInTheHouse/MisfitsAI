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

  it "saves an accessory title that matches the options a men's profile keeps" do
    add_three_piece_closet
    user.profile.update!(gender: "male")

    accessory = described_class.call(user: user).find { |rec| rec.category == "accessory" }
    shapes = accessory.options.map { |opt| opt["shape"] }.uniq

    expect(accessory.title).not_to include("Hoops")
    expect(shapes.size).to eq(1)
    expect(%w[belt watch]).to include(shapes.first)
    expect(accessory.title.downcase).to include(shapes.first)
  end

  it "renames a gap when the gender filter drops a product the headline names" do
    user.profile.update!(gender: "male")
    allow(Shopping::Catalog).to receive(:all).and_return([ mixed_accessory_gap ])

    rec = described_class.call(user: user).find { |row| row.gap_key == "mixed_accessory" }

    expect(rec.title).to eq("Classic Leather Belt")
    expect(rec.title).not_to include("Hoops")
    expect(rec.options.map { |opt| opt["shape"] }).to eq([ "belt" ])
  end

  def add_three_piece_closet
    user.garments.create!(
      name: "Tee",
      category: "top",
      formality: "casual",
      sub_category: "tee",
      color_primary: "white",
      source: "manual"
    )
    user.garments.create!(
      name: "Shorts",
      category: "bottom",
      formality: "casual",
      sub_category: "shorts",
      color_primary: "navy",
      source: "manual"
    )
    user.garments.create!(
      name: "Nehru Jacket",
      category: "outerwear",
      formality: "casual",
      sub_category: "jacket",
      color_primary: "cream",
      source: "manual"
    )
  end

  def mixed_accessory_gap
    {
      gap_key: "mixed_accessory",
      title: "Minimalist Gold Hoops or Leather Belt",
      category: "accessory",
      sub_category: "jewelry",
      color_primary: "gold",
      formality: "smart_casual",
      seasonality: "all_season",
      occasions: %w[casual],
      base_impact: 70,
      matcher: ->(_garment) { false },
      options: [
        {
          "brand" => "Mejuri",
          "name" => "Chunky Medium Hoops",
          "price_cents" => 7800,
          "currency" => "USD",
          "color" => "gold",
          "gender" => "women",
          "styles" => %w[minimalist],
          "url" => "https://mejuri.com/search?q=hoops",
          "shape" => "hoops"
        },
        {
          "brand" => "Anderson's",
          "name" => "Classic Smooth Leather Dress Belt",
          "price_cents" => 11500,
          "currency" => "USD",
          "color" => "black",
          "gender" => "unisex",
          "styles" => %w[classic],
          "url" => "https://www.mrporter.com/en-us/search/andersons+belt",
          "shape" => "belt"
        }
      ]
    }
  end
end
