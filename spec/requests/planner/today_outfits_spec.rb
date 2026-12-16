# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Today's outfits timeline (issue #8)", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user, :onboarded, time_zone: "America/New_York") }
  let(:zone) { ActiveSupport::TimeZone[user.time_zone] }
  let(:plan) { Planner::WeekPlanner.ensure_week!(user:) }
  let(:shirt) { create(:garment, :top, user:, name: "Oxford Shirt") }

  before do
    travel_to zone.parse("2026-10-21 08:00") # Wednesday
    sign_in user
  end

  def outfit(date:, index: 0, **attrs)
    create(:outfit_recommendation, week_plan: plan, date:, segment_index: index, top: shirt, **attrs)
  end

  it "shows today's outfits in time order, with times and change reasons" do
    outfit(date: Date.new(2026, 10, 21), index: 1, event_type: "work_meeting", segment_label: "Morning: Standup",
           starts_at: zone.parse("2026-10-21 10:00"), ends_at: zone.parse("2026-10-21 11:00"),
           change_reason: "Change after your workout.")
    outfit(date: Date.new(2026, 10, 21), index: 0, event_type: "gym", starts_at: zone.parse("2026-10-21 07:00"))

    get today_outfits_path

    expect(response).to have_http_status(:ok)
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("h1").text).to eq("Today's outfits")
    items = html.css(".timeline-segment")
    expect(items.map { _1.at_css(".pill").text }).to eq([ "Gym", "Work meeting" ])
    expect(items[1].text).to include("10:00 AM", "11:00 AM", "Morning: Standup", "Change after your workout.")
    expect(html.text).to include("2 outfits today")
  end

  it "shows another day of the week and links to its neighbours" do
    outfit(date: Date.new(2026, 10, 19), event_type: "casual")
    get today_outfits_path(date: "2026-10-19")
    html = Nokogiri::HTML(response.body)
    nav = html.at_css("nav[aria-label=Day]")
    expect(html.at_css("h1").text).to eq("Monday's outfits")
    expect(nav.text).to include("Monday, October 19")
    expect(nav.css("a").map(&:text)).to eq([ "← Sunday", "Tuesday →" ])
  end

  it "steps back to the previous Sunday and stops there" do
    sunday = Date.new(2026, 10, 18)
    previous_plan = create(:week_plan, user:, week_start: sunday.beginning_of_week(:monday))
    create(:outfit_recommendation, week_plan: previous_plan, date: sunday, segment_index: 0,
                                   top: shirt, event_type: "casual")

    get today_outfits_path(date: "2026-10-19")
    sunday_link = Nokogiri::HTML(response.body).at_css("nav[aria-label=Day] a")
    expect(sunday_link.text).to eq("← Sunday")

    get sunday_link["href"]
    html = Nokogiri::HTML(response.body)
    nav = html.at_css("nav[aria-label=Day]")
    expect(html.at_css("h1").text).to eq("Sunday's outfits")
    expect(nav.text).to include("Sunday, October 18")
    expect(html.text).to include("Oxford Shirt")
    expect(nav.css("a").map(&:text)).to eq([ "Monday →" ])
  end

  it "uses the empty state when the previous Sunday has no plan" do
    get today_outfits_path(date: "2026-10-18")
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("h1").text).to eq("Sunday's outfits")
    expect(html.text).to include("Plan your week first.", "Go to Calendar")
    expect(html.css("nav[aria-label=Day] a").map(&:text)).to eq([ "Monday →" ])
  end

  it "does not offer a day after the current Sunday" do
    get today_outfits_path(date: "2026-10-25")
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("h1").text).to eq("Sunday's outfits")
    expect(html.css("nav[aria-label=Day] a").map(&:text)).to eq([ "← Saturday" ])
  end

  it "falls back to today for a date outside the week or an invalid one" do
    [ "2026-11-30", "2026-10-11", "not-a-date" ].each do |date|
      get today_outfits_path(date:)
      expect(Nokogiri::HTML(response.body).at_css("h1").text).to eq("Today's outfits")
    end
  end

  it "flags pieces that are in the laundry (#9)" do
    shirt.update!(laundry_status: "in_laundry")
    outfit(date: Date.new(2026, 10, 21), event_type: "casual")
    get today_outfits_path
    expect(Nokogiri::HTML(response.body).at_css(".timeline-segment").text).to include("Oxford Shirt", "In laundry")
  end

  let(:reading) do
    { temp_f: 60, condition: "Rain", location: "New York", date: Date.new(2026, 12, 15), fallback: false }
  end

  it "shows current conditions and a shorts note" do
    allow(Planner::Weather).to receive(:current_for).and_return(reading)
    shorts = create(:garment, :bottom, user:, name: "Pink Shorts", sub_category: "shorts")
    outfit(date: Date.new(2026, 10, 21), event_type: "date_night", bottom: shorts)

    get today_outfits_path

    expect(response.body).to include("Current conditions in New York · Rain · 60°F")
    expect(response.body).to include("Rain, 60°F — shorts are a light pick for this weather.")
  end

  it "shows current conditions without a shorts note for chinos" do
    allow(Planner::Weather).to receive(:current_for).and_return(reading)
    chinos = create(:garment, :bottom, user:, name: "Dark Chinos", sub_category: "chinos")
    outfit(date: Date.new(2026, 10, 21), bottom: chinos)

    get today_outfits_path

    expect(response.body).to include("Current conditions in New York · Rain · 60°F")
    expect(response.body).not_to include("shorts are a light pick for this weather")
  end

  it "asks to plan the week when there are no outfits" do
    get today_outfits_path
    html = Nokogiri::HTML(response.body)
    expect(html.text).to include("Plan your week first.")
    back = html.css("a").find { _1.text.strip == "Back to outfits" }
    calendar = html.css("a").find { _1.text.strip == "Go to Calendar" }
    expect(back["href"]).to eq(outfits_path)
    expect(calendar["href"]).to eq(week_plan_path)
  end

  it "drops the timeline rail for a single outfit and balances the caption" do
    striped = create(:garment, :top, user:, name: "Striped T Shirt")
    outfit(date: Date.new(2026, 10, 21), top: striped)
    get today_outfits_path
    html = Nokogiri::HTML(response.body)
    segment = html.at_css(".timeline-segment")
    caption = segment.at_css("span.line-clamp-2")
    expect(html.at_css("ol[aria-label='Outfit timeline']")["class"]).not_to include("border-l")
    expect(segment.css("span[aria-hidden='true']")).to be_empty
    expect(caption.text).to eq("Striped T Shirt")
    expect(caption["class"]).to include("text-balance", "line-clamp-2")
    expect(caption.parent["class"]).to include("w-24")
    expect(caption.parent.at_css(".w-16.h-16")).to be_present
  end

  it "draws a rail and a dot on each segment when the day has two outfits" do
    outfit(date: Date.new(2026, 10, 21), index: 0, event_type: "gym")
    outfit(date: Date.new(2026, 10, 21), index: 1, event_type: "work_meeting")
    get today_outfits_path
    html = Nokogiri::HTML(response.body)
    expect(html.at_css("ol[aria-label='Outfit timeline']")["class"]).to include("border-l", "border-[var(--line-strong)]")
    expect(html.css(".timeline-segment span[aria-hidden='true']").size).to eq(2)
  end

  describe "PATCH /outfits/:id/wear" do
    let!(:rec) { outfit(date: Date.new(2026, 10, 21), event_type: "casual") }

    it "toggles worn and re-renders the segment for Turbo" do
      patch wear_outfit_path(rec), as: :turbo_stream
      expect(rec.reload.worn_at).to eq(Time.current)
      expect(response.body).to include(%(target="timeline_outfit_recommendation_#{rec.id}"), "Worn ✓ (undo)")

      patch wear_outfit_path(rec)
      expect(rec.reload.worn_at).to be_nil
      expect(response).to redirect_to(today_outfits_path(date: "2026-10-21"))
    end

    it "does not restore the timeline dot when a single outfit is marked worn" do
      patch wear_outfit_path(rec), as: :turbo_stream
      expect(response.body).to include("timeline-segment", "Worn ✓ (undo)")
      expect(response.body).not_to include("-left-[7px]")
    end

    it "keeps the timeline dot when one of two outfits is marked worn" do
      outfit(date: rec.date, index: 1, event_type: "gym")
      patch wear_outfit_path(rec), as: :turbo_stream
      expect(response.body).to include("-left-[7px]", "Worn ✓ (undo)")
    end

    it "returns 404 for another user's outfit" do
      other_plan = create(:week_plan, user: create(:user, :onboarded))
      other = create(:outfit_recommendation, week_plan: other_plan)
      patch wear_outfit_path(other)
      expect(response).to have_http_status(:not_found)
      expect(other.reload.worn_at).to be_nil
    end
  end
end
