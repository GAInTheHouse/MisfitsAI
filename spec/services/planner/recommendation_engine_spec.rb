require "rails_helper"
RSpec.describe Planner::RecommendationEngine do
  describe "forecast outerwear" do
    let(:garments) { [] }
    let(:events) { [ double(date: Date.today, event_type: "casual", chain: nil) ] }
    let(:context) { double(avoided_colors: [], favorite_colors: [], color_tone: nil, measurements: nil, gender: nil) }
    before do
      allow_any_instance_of(Planner::RecommendationEngine).to receive(:pick_outerwear).and_return(double(id: 1, category: "outerwear"))
      allow_any_instance_of(Planner::RecommendationEngine).to receive(:pick).and_return(double(id: 2, category: "top"))
      allow_any_instance_of(Planner::RecommendationEngine).to receive(:pick_shoes).and_return(double(id: 3, category: "shoes"))
    end
    it "adds outerwear when the forecast is cold" do
      forecasts = { Date.today => { temp_f: 40, condition: "cloudy" } }
      outfits = described_class.call(garments: garments, events: events, context: context, forecasts: forecasts)
      expect(outfits.first.outerwear).not_to be_nil
    end
    it "omits outerwear when hot" do
      forecasts = { Date.today => { temp_f: 85, condition: "sunny" } }
      outfits = described_class.call(garments: garments, events: events, context: context, forecasts: forecasts)
      expect(outfits.first.outerwear).to be_nil
    end
  end

  describe "cold weather stays inside pick_outerwear" do
    let(:user) { create(:user) }
    let(:context) { Profiles.for(user) }
    let(:date) { Date.new(2026, 12, 16) }
    let(:forecasts) { { date => { temp_f: 40, condition: "cloudy" } } }
    let(:tee) { create(:garment, :top, user:, formality: "casual", name: "Striped Tee") }
    let(:shorts) { create(:garment, :bottom, user:, formality: "casual", name: "Pink Shorts") }
    let(:jacket) { create(:garment, :outerwear, user:, formality: "smart_casual", name: "Nehru Jacket") }
    let(:garments) { [ tee, shorts, jacket ] }

    def suggest(event_type)
      event = Data.define(:date, :event_type).new(date:, event_type:)
      described_class.call(garments:, events: [ event ], context:, forecasts:).first
    end

    it "does not assign a jacket on a gym day below 60F" do
      outfit = suggest("gym")

      expect(outfit.outerwear).to be_nil
      expect(outfit.top).to eq(tee)
      expect(outfit.bottom).to eq(shorts)
    end

    it "may still assign that jacket to a work meeting in the same forecast" do
      expect(suggest("work_meeting").outerwear).to eq(jacket)
    end
  end
end
