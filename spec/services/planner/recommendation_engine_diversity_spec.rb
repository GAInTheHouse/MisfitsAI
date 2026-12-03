# frozen_string_literal: true

require "rails_helper"

RSpec.describe Planner::RecommendationEngine, "weekly diversity and sleepwear exclusion" do
  let(:context) do
    Struct.new(:gender, :measurements, :avoided_colors, :favorite_colors, :color_tone, keyword_init: true)
          .new(avoided_colors: [], favorite_colors: [])
  end

  def garment(id:, name:, category:, sub_category: nil, formality: nil, times_recommended: 0)
    Garment.new(
      id: id, name: name, category: category, sub_category: sub_category,
      formality: formality, times_recommended: times_recommended,
      laundry_status: "clean", hidden_from_recommendations: false
    )
  end

  def week_events(types)
    types.map.with_index do |type, i|
      Data.define(:date, :event_type).new(date: Date.current + i, event_type: type)
    end
  end

  let(:grey_pj)     { garment(id: 1, name: "Grey PJ",             category: "bottom") }
  let(:black_jeans) { garment(id: 2, name: "Black Jeans",         category: "bottom", sub_category: "jeans") }
  let(:olive_tee)   { garment(id: 3, name: "Olive Green T-Shirt", category: "top",    sub_category: "t-shirt") }
  let(:beige_bomber) { garment(id: 4, name: "Beige Bomber",        category: "outerwear") }

  let(:closet) { [ grey_pj, black_jeans, olive_tee, beige_bomber ] }

  # Mixed week matching the DEMO_WEEK: 3 work_meetings, gym, date_night, casual, none.
  let(:mixed_week) do
    week_events(%w[work_meeting work_meeting gym work_meeting date_night casual none])
  end

  # Comparisons use object identity: Garment.new records have nil primary keys, so AR's == falls
  # back to Object#== (reference equality). pick() returns the exact same Ruby objects from the
  # garments array, so "result.first.bottom == black_jeans" tests that the same instance was chosen.

  describe "sleepwear exclusion on formal events" do
    it "prefers jeans over PJ on a work_meeting day" do
      result = described_class.call(garments: closet, events: week_events([ "work_meeting" ]), context:)
      expect(result.first.bottom).to equal(black_jeans)
    end

    it "prefers jeans over PJ on a date_night day" do
      result = described_class.call(garments: closet, events: week_events([ "date_night" ]), context:)
      expect(result.first.bottom).to equal(black_jeans)
    end

    it "does not penalise PJ on a casual day" do
      result = described_class.call(garments: [ grey_pj, olive_tee ], events: week_events([ "casual" ]), context:)
      expect(result.first.bottom).to equal(grey_pj)
    end

    it "falls back to PJ on work_meeting when it is the only bottom" do
      result = described_class.call(garments: [ grey_pj, olive_tee ], events: week_events([ "work_meeting" ]), context:)
      expect(result.first.bottom).not_to be_nil
    end
  end

  describe "rotation with two bottoms (mixed week)" do
    it "assigns jeans on work_meeting and date_night days" do
      result = described_class.call(garments: closet, events: mixed_week, context:)
      formal_days = result.select { |r| %w[work_meeting date_night].include?(r.event_type) }
      expect(formal_days.map(&:bottom).uniq).to eq([ black_jeans ])
    end

    it "shows two distinct bottoms across the week" do
      result = described_class.call(garments: closet, events: mixed_week, context:)
      # Uses object identity (.uniq on unsaved AR records compares by reference)
      unique_bottoms = result.map(&:bottom).compact.uniq
      expect(unique_bottoms.size).to be > 1
    end
  end

  describe "@week_counts rotation (DB-backed garments with real ids)" do
    let(:user) { create(:user) }
    let(:tee)      { create(:garment, :top,    user:, formality: "casual",      name: "Tee") }
    let(:jeans)    { create(:garment, :bottom, user:, formality: "casual",      name: "Blue Jeans") }
    let(:trousers) { create(:garment, :bottom, user:, formality: "casual",      name: "Grey Trousers") }

    it "alternates between two casual bottoms across a full casual week" do
      events = week_events(%w[casual casual casual casual casual casual casual])
      result = described_class.call(
        garments: [ tee, jeans, trousers ], events:,
        context: Profiles.for(user)
      )
      bottom_ids = result.map { |r| r.bottom&.id }.compact
      expect(bottom_ids.uniq.size).to eq(2), "expected both bottoms to appear, got: #{bottom_ids.inspect}"
    end

    it "does not use the same bottom on more than ceil(7/2) days when two exist" do
      events = week_events(%w[casual casual casual casual casual casual casual])
      result = described_class.call(
        garments: [ tee, jeans, trousers ], events:,
        context: Profiles.for(user)
      )
      bottom_ids = result.map { |r| r.bottom&.id }.compact
      max_repeats = bottom_ids.tally.values.max
      expect(max_repeats).to be <= 4  # ceil(7/2)
    end
  end
end
