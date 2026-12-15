# frozen_string_literal: true

require "rails_helper"

RSpec.describe Shopping::GapAnalyzer do
  let(:user) { User.create!(email: "gap-#{SecureRandom.hex(4)}@example.com", password: "password123") }

  def black_blazer_brands
    gap = described_class.call(user: user).find { |g| g[:item][:gap_key] == "black_blazer" }
    gap[:options].map { |opt| opt["brand"] }
  end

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

  it "describes an empty shoe closet without saying pieces and counts the whole wardrobe" do
    add_three_piece_closet

    gaps = described_class.call(user: user)
    keys = gaps.map { |gap| gap[:item][:gap_key] }

    expect(keys).to include("white_sneakers", "business_shoes", "black_blazer")
    expect(gaps.count { |gap| gap[:item][:category] == "accessory" }).to eq(1)

    shoes = gaps.select { |gap| gap[:item][:category] == "shoes" }
    expect(shoes.map { |gap| gap[:rationale] }).to all(include("You currently have no shoes in your wardrobe"))
    expect(shoes.map { |gap| gap[:rationale] }.join).not_to include("shoes pieces")

    blazer = gaps.find { |gap| gap[:item][:gap_key] == "black_blazer" }
    expect(blazer[:rationale]).to include("3 existing pieces")
    expect(blazer[:rationale]).not_to include("2 existing pieces")
  end

  it "mentions date night only after the wardrobe sentence, and not on business pieces" do
    add_three_piece_closet
    plan = create(:week_plan, user: user)
    create(:week_event, week_plan: plan, event_type: "date_night", date: Date.current)

    gaps = described_class.call(user: user)
    loafers = gaps.find { |gap| gap[:item][:gap_key] == "business_shoes" }
    blazer = gaps.find { |gap| gap[:item][:gap_key] == "black_blazer" }
    sneakers = gaps.find { |gap| gap[:item][:gap_key] == "white_sneakers" }

    expect(loafers[:rationale]).not_to include("date night")
    expect(blazer[:rationale]).not_to include("date night")
    expect(loafers[:impact_score]).to eq(94)
    expect(sneakers[:rationale]).to include("You currently have no shoes in your wardrobe")
    expect(sneakers[:rationale].index("You currently have no shoes in your wardrobe")).to be < sneakers[:rationale].index("date night")
  end

  it "puts the work-meeting sentence after the wardrobe sentence" do
    add_three_piece_closet
    plan = create(:week_plan, user: user)
    create(:week_event, week_plan: plan, event_type: "work_meeting", date: Date.current)
    create(:week_event, week_plan: plan, event_type: "work_meeting", date: Date.current + 1)

    blazer = described_class.call(user: user).find { |gap| gap[:item][:gap_key] == "black_blazer" }

    expect(blazer[:rationale]).to include("work meetings")
    expect(blazer[:rationale].index("existing pieces")).to be < blazer[:rationale].index("work meetings")
  end

  it "ranks a saved brand ahead of a cheaper one" do
    user.profile.update!(gender: "male", brands: [ "Zara" ])

    brands = black_blazer_brands
    expect(brands.index("Zara")).to be < brands.index("Uniqlo")
  end

  it "keeps the cheaper brand first when no brands are saved" do
    user.profile.update!(gender: "male", brands: [])

    brands = black_blazer_brands
    expect(brands.index("Uniqlo")).to be < brands.index("Zara")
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
end
