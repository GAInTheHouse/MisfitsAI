# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Limited wardrobe banner", type: :request do
  let(:user) { create(:user, :onboarded) }
  let(:plan) { Planner::WeekPlanner.ensure_week!(user:) }

  before { sign_in user }

  def recommend(offset:, event_type:, top:, bottom:, outerwear: nil, segment_index: 0)
    create(:outfit_recommendation,
           week_plan: plan,
           date: plan.week_start + offset,
           segment_index:,
           event_type:,
           top:,
           bottom:,
           outerwear:)
  end

  def add_more_items_link
    Nokogiri::HTML(response.body).css("a").find { _1.text == "Add more items" }
  end

  it "names the repeating pieces and the jacket that was left off" do
    tee = create(:garment, :top, user:, name: "Striped T Shirt")
    shorts = create(:garment, :bottom, user:, name: "Pink Shorts")
    create(:garment, :outerwear, user:, name: "Nehru jacket")
    recommend(offset: 0, event_type: "none", top: tee, bottom: shorts)
    recommend(offset: 1, event_type: "date_night", top: tee, bottom: shorts)

    get outfits_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Limited wardrobe — expect repeats")
    expect(response.body).to include("Striped T Shirt")
    expect(response.body).to include("Pink Shorts")
    expect(response.body).to include("in every outfit this week")
    expect(response.body).to include("Your Nehru jacket is not in these outfits.")
    expect(response.body).not_to include("will appear every day")
    link = add_more_items_link
    expect(link).to be_present
    expect(link["class"]).to include("whitespace-nowrap")
    expect(link["href"]).to eq(wardrobe_path)
  end

  it "does not say the jacket was left off when every outfit includes it" do
    tee = create(:garment, :top, user:, name: "Striped T Shirt")
    shorts = create(:garment, :bottom, user:, name: "Pink Shorts")
    jacket = create(:garment, :outerwear, user:, name: "Nehru jacket")
    recommend(offset: 0, event_type: "work_meeting", top: tee, bottom: shorts, outerwear: jacket)
    recommend(offset: 1, event_type: "casual", top: tee, bottom: shorts, outerwear: jacket)

    get outfits_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Nehru jacket")
    expect(response.body).to include("in every outfit this week")
    expect(response.body).not_to include("not in these outfits")
    expect(response.body).not_to include("will appear every day")
  end

  it "skips the banner when nothing is a singleton and the outfits vary" do
    tee = create(:garment, :top, user:, name: "Striped T Shirt")
    other_top = create(:garment, :top, user:, name: "Second Tee")
    shorts = create(:garment, :bottom, user:, name: "Pink Shorts")
    other_bottom = create(:garment, :bottom, user:, name: "Other Shorts")
    recommend(offset: 0, event_type: "casual", top: tee, bottom: shorts)
    recommend(offset: 1, event_type: "casual", top: other_top, bottom: other_bottom)

    get outfits_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Limited wardrobe")
    expect(response.body).not_to include("Add more items")
    expect(response.body).to include("Striped T Shirt", "Second Tee")
  end
end
