# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Outfits day tabs", type: :request do
  let(:user) { create(:user, :onboarded) }

  before do
    sign_in user
    plan = Planner::WeekPlanner.ensure_week!(user: user)
    top = create(:garment, user: user, category: "top", name: "Crisp Tee",
                 formality: "casual", source: "manual", image_status: "placeholder")
    bottom = create(:garment, user: user, category: "bottom", name: "Dark Chinos",
                    formality: "casual", source: "manual", image_status: "placeholder")
    [ 0, 2 ].each do |offset|
      create(:outfit_recommendation,
             week_plan: plan,
             date: plan.week_start + offset,
             segment_index: 0,
             event_type: "casual",
             top: top,
             bottom: bottom)
    end
  end

  it "renders interactive day tabs with cursor-pointer, active state, and hint" do
    get outfits_path(day: 0)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Tap a day to see that day&apos;s outfits")
    expect(response.body).to include("cursor-pointer")
    expect(response.body).to include('aria-selected="true"')
    expect(response.body).to include('data-shared--tabs-index-param="2"')
  end

  let(:reading) do
    { temp_f: 60, condition: "Rain", location: "New York", date: Date.new(2026, 12, 15), fallback: false }
  end

  it "shows current conditions and skips the shorts note for chinos" do
    allow(Planner::Weather).to receive(:current_for).and_return(reading)

    get outfits_path

    expect(response.body).to include("Current conditions in New York · Rain · 60°F")
    expect(response.body).not_to include("shorts are a light pick for this weather")
  end

  it "notes a shorts recommendation in the rain" do
    allow(Planner::Weather).to receive(:current_for).and_return(reading)
    shorts = create(:garment, user:, category: "bottom", name: "Pink Shorts", sub_category: "shorts")
    Planner::WeekPlanner.ensure_week!(user:).outfit_recommendations.order(:date).first.update!(bottom: shorts)

    get outfits_path

    expect(response.body).to include("Current conditions in New York · Rain · 60°F")
    expect(response.body).to include("Rain, 60°F — shorts are a light pick for this weather.")
  end

  it "links to today's outfits from the header" do
    get outfits_path
    link = Nokogiri::HTML(response.body).at_css("a[href='#{today_outfits_path}']")
    expect(link.text).to eq("Today's outfits")
  end

  it "links to today's outfits before the week has outfits" do
    sign_in create(:user, :onboarded)
    get outfits_path
    html = Nokogiri::HTML(response.body)
    expect(html.text).to include("No outfits yet")
    expect(html.at_css("a[href='#{today_outfits_path}']").text).to eq("Today's outfits")
  end
end
