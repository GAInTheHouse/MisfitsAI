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
    expect(html.text).not_to include("ready to wash")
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
    segment = Nokogiri::HTML(response.body).at_css(".timeline-segment").text
    expect(segment).to include("Oxford Shirt", "In laundry")
    expect(segment).not_to include("ready to wash")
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
      expect(shirt.reload).to be_in_laundry
      expect(shirt.wears_since_wash).to eq(1)
      expect(response.body).to include(
        %(target="timeline_outfit_recommendation_#{rec.id}"),
        %(target="flash"),
        "Worn ✓ (undo)",
        "Oxford Shirt is ready to wash after 1 wear"
      )

      patch wear_outfit_path(rec)
      expect(rec.reload.worn_at).to be_nil
      expect(shirt.reload).to be_clean
      expect(shirt.wears_since_wash).to eq(0)
      expect(response).to redirect_to(today_outfits_path(date: "2026-10-21"))
      expect(flash[:notice]).to eq("Undid that wear. Oxford Shirt is clean again (0 of 1).")
      follow_redirect!
      expect(response.body).not_to include("ready to wash")
    end

    it "explains a top that hit its wash limit and a bottom that stayed clean" do
      tee = create(:garment, :top, user:, name: "Striped T Shirt")
      shorts = create(:garment, :bottom, user:, name: "Pink Shorts")
      monday = create(:outfit_recommendation, week_plan: plan, date: Date.new(2026, 10, 19), top: tee, bottom: shorts)

      patch wear_outfit_path(monday), as: :turbo_stream

      expect(tee.reload).to be_in_laundry
      expect(tee.wears_since_wash).to eq(1)
      expect(shorts.reload).to be_clean
      expect(shorts.wears_since_wash).to eq(1)
      expect(response.body).to include(
        %(target="flash"),
        "Worn ✓ (undo)",
        "Striped T Shirt is ready to wash after 1 wear",
        "Pink Shorts is still clean (1 of 3)",
        "Clean · 1/3 wears.",
        "In laundry — ready to wash after 1 wear.",
        %(href="#{wear_history_path}")
      )

      patch wear_outfit_path(monday), as: :turbo_stream

      expect(tee.reload).to be_clean
      expect(tee.wears_since_wash).to eq(0)
      expect(shorts.reload).to be_clean
      expect(shorts.wears_since_wash).to eq(0)
      expect(flash[:notice]).to eq("Undid that wear. Striped T Shirt is clean again (0 of 1).")
      expect(response.body).to include("I wore this")
      expect(response.body).not_to include("ready to wash")
    end

    it "redirects a non-Turbo confirm with the same notice" do
      shorts = create(:garment, :bottom, user:, name: "Pink Shorts")
      paired = create(:outfit_recommendation, week_plan: plan, date: Date.new(2026, 10, 20), top: shirt, bottom: shorts)

      patch wear_outfit_path(paired)

      expect(response).to redirect_to(today_outfits_path(date: "2026-10-20"))
      expect(flash[:notice]).to eq(
        "Oxford Shirt is ready to wash after 1 wear. Pink Shorts is still clean (1 of 3). " \
        "Undo if you didn't wear this, or mark it washed in Laundry & wear history."
      )
      follow_redirect!
      expect(response.body).to include("ready to wash after 1 wear", "Clean · 1/3 wears.", "Laundry &amp; wear history")
    end

    it "names every piece that crossed its limit, including a bottom and a dress" do
      dress = create(:garment, :dress, user:, name: "Linen Dress")
      shorts = create(:garment, :bottom, user:, name: "Pink Shorts", wash_threshold: 1)
      first = create(:outfit_recommendation, week_plan: plan, date: Date.new(2026, 10, 19), segment_index: 1, dress:, bottom: shorts)
      second = create(:outfit_recommendation, week_plan: plan, date: Date.new(2026, 10, 20), segment_index: 1, dress:, bottom: shorts)

      patch wear_outfit_path(first), as: :turbo_stream

      expect(shorts.reload).to be_in_laundry
      expect(dress.reload).to be_clean
      expect(dress.wears_since_wash).to eq(1)
      expect(flash[:notice]).to include("Pink Shorts is ready to wash after 1 wear")
      expect(flash[:notice]).to include("Linen Dress is still clean (1 of 2)")
      expect(flash[:notice]).not_to include("Linen Dress is ready to wash")

      patch wear_outfit_path(second), as: :turbo_stream

      expect(dress.reload).to be_in_laundry
      expect(dress.wears_since_wash).to eq(2)
      expect(flash[:notice]).to include("Linen Dress is ready to wash after 2 wears")
      expect(flash[:notice]).not_to include("Pink Shorts is ready to wash")
      expect(flash[:notice]).not_to include("still clean")
    end

    it "does not say this click sent a piece that was already in the laundry" do
      shorts = create(:garment, :bottom, user:, name: "Pink Shorts", laundry_status: "in_laundry")
      dirty = create(:outfit_recommendation, week_plan: plan, date: Date.new(2026, 10, 19), segment_index: 2, bottom: shorts)

      patch wear_outfit_path(dirty), as: :turbo_stream

      expect(shorts.reload).to be_in_laundry
      expect(shorts.wears_since_wash).to eq(1)
      expect(flash[:notice]).to eq("Marked as worn. Nothing is due for laundry yet.")
      expect(response.body).to include("In laundry")
      expect(response.body).not_to include("ready to wash")
    end

    it "does not call a clean piece restored when the wear never reached the limit" do
      shorts = create(:garment, :bottom, user:, name: "Pink Shorts")
      only_shorts = create(:outfit_recommendation, week_plan: plan, date: Date.new(2026, 10, 19), segment_index: 3, bottom: shorts)

      patch wear_outfit_path(only_shorts), as: :turbo_stream

      expect(shorts.reload).to be_clean
      expect(flash[:notice]).to eq("Marked as worn. Nothing is due for laundry yet.")
      expect(response.body).to include("Clean · 1/3 wears.")
      expect(response.body).not_to include("ready to wash")

      patch wear_outfit_path(only_shorts), as: :turbo_stream

      expect(shorts.reload).to be_clean
      expect(shorts.wears_since_wash).to eq(0)
      expect(flash[:notice]).to eq("Undid that wear.")
      expect(response.body).not_to include("clean again")
      expect(response.body).not_to include("ready to wash")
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
