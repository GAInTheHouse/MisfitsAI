# frozen_string_literal: true

require "rails_helper"

RSpec.describe Planner::RecommendationEngine, "selection edge cases" do
  let(:user) { create(:user) }
  let(:context) { Profiles.for(user) }

  def suggest(garments, event_type:, recently_worn_ids: Set.new, context: nil, **kwargs)
    event = Data.define(:date, :event_type).new(date: Date.current, event_type:)
    described_class.call(
      garments:, events: [ event ], context: context || self.context, recently_worn_ids:, **kwargs
    ).first
  end

  it "prefers a dress on date night when one is available" do
    dress = create(:garment, user:, category: "dress", formality: "smart_casual", name: "Midi Dress")
    top = create(:garment, :top, user:, formality: "smart_casual", name: "Blouse")
    bottom = create(:garment, :bottom, user:, formality: "smart_casual", name: "Skirt")
    shoes = create(:garment, :shoes, user:, formality: "smart_casual")

    outfit = suggest([ dress, top, bottom, shoes ], event_type: "date_night")

    expect(outfit.dress).to eq(dress)
    expect(outfit.top).to be_nil
    expect(outfit.bottom).to be_nil
  end

  it "treats a none event like casual" do
    tee = create(:garment, :top, user:, formality: "casual", name: "Tee", times_recommended: 0)
    jeans = create(:garment, :bottom, user:, formality: "casual", name: "Jeans")
    shoes = create(:garment, :shoes, user:, formality: "casual")
    garments = [ tee, jeans, shoes ]

    none_outfit = suggest(garments, event_type: "none")
    casual_outfit = suggest(garments, event_type: "casual")

    expect(none_outfit.top).to eq(casual_outfit.top)
    expect(none_outfit.bottom).to eq(casual_outfit.bottom)
  end

  it "deprioritizes recently worn pieces when scores tie" do
    worn = create(:garment, :top, user:, formality: "casual", times_recommended: 2, name: "Worn Tee")
    fresh = create(:garment, :top, user:, formality: "casual", times_recommended: 2, name: "Fresh Tee")
    jeans = create(:garment, :bottom, user:, formality: "casual")
    shoes = create(:garment, :shoes, user:, formality: "casual")

    outfit = suggest([ worn, fresh, jeans, shoes ], event_type: "casual", recently_worn_ids: Set[worn.id])

    expect(outfit.top).to eq(fresh)
  end

  it "avoids colors the user marked as disliked" do
    user.profile.update!(avoided_colors: %w[red])
    red = create(:garment, :top, user:, color_primary: "red", formality: "casual", times_recommended: 0)
    blue = create(:garment, :top, user:, color_primary: "blue", formality: "casual", times_recommended: 0)
    jeans = create(:garment, :bottom, user:, formality: "casual")
    shoes = create(:garment, :shoes, user:, formality: "casual")

    outfit = suggest([ red, blue, jeans, shoes ], event_type: "casual", context: Profiles.for(user.reload))

    expect(outfit.top).to eq(blue)
  end

  it "skips hoodies for work meetings" do
    hoodie = create(:garment, :top, user:, sub_category: "hoodie", formality: "casual", name: "Gray Hoodie")
    oxford = create(:garment, :top, user:, sub_category: "shirt", formality: "business", name: "Oxford Shirt")
    pants = create(:garment, :bottom, user:, formality: "business", sub_category: "dress_pants")
    shoes = create(:garment, :shoes, user:, formality: "business", name: "Loafers")

    outfit = suggest([ hoodie, oxford, pants, shoes ], event_type: "work_meeting")

    expect(outfit.top).to eq(oxford)
  end

  def selection_context(**attrs)
    Struct.new(:gender, :measurements, :avoided_colors, :favorite_colors, :color_tone, keyword_init: true).new(
      gender: nil, measurements: nil, avoided_colors: [], favorite_colors: [], color_tone: nil, **attrs
    )
  end

  it "prefers a warm color for a warm palette and a cool color for a cool one" do
    red = create(:garment, :top, user:, formality: "casual", color_primary: "red", name: "Red Tee")
    blue = create(:garment, :top, user:, formality: "casual", color_primary: "blue", name: "Blue Tee")
    jeans = create(:garment, :bottom, user:, formality: "casual")
    shoes = create(:garment, :shoes, user:, formality: "casual")
    closet = [ red, blue, jeans, shoes ]

    warm = suggest(closet, event_type: "casual", context: selection_context(color_tone: "warm"))
    cool = suggest(closet, event_type: "casual", context: selection_context(color_tone: "cool"))

    expect(warm.top).to eq(red)
    expect(cool.top).to eq(blue)
  end

  it "picks the size band that matches chest or waist, and ignores size when there is no measurement" do
    bands = { 80 => "xs", 84 => "s", 88 => "m", 94 => "l", 100 => "xl", 110 => "xxl" }
    tops = bands.values.map do |size|
      create(:garment, :top, user:, formality: "casual", size:, name: "#{size} tee", color_primary: "black")
    end
    tops << create(:garment, :top, user:, formality: "casual", size: nil, name: "Unsized tee", color_primary: "black")
    tops << create(:garment, :top, user:, formality: "casual", size: "free", name: "Free tee", color_primary: "black")
    jeans = create(:garment, :bottom, user:, formality: "casual")
    shoes = create(:garment, :shoes, user:, formality: "casual")
    closet = tops + [ jeans, shoes ]

    bands.each do |chest, size|
      outfit = suggest(closet, event_type: "casual", context: selection_context(measurements: { chest_cm: chest }))
      expect(outfit.top.size).to eq(size)
    end

    from_waist = suggest(closet, event_type: "casual",
                          context: selection_context(measurements: { chest_cm: nil, waist_cm: 94 }))
    expect(from_waist.top.size).to eq("l")

    unsized = suggest(closet, event_type: "casual", context: selection_context(measurements: nil))
    unmeasured = suggest(closet, event_type: "casual", context: selection_context(measurements: {}))
    lowest_id = tops.min_by(&:id)
    expect(unsized.top).to eq(lowest_id)
    expect(unmeasured.top).to eq(lowest_id)
  end

  it "keeps a size match even when that color is avoided" do
    avoided = create(:garment, :top, user:, formality: "casual", size: "l", color_primary: "red", name: "Red Large")
    other = create(:garment, :top, user:, formality: "casual", size: "xs", color_primary: "blue", name: "Blue Small")
    jeans = create(:garment, :bottom, user:, formality: "casual")
    shoes = create(:garment, :shoes, user:, formality: "casual")

    outfit = suggest(
      [ avoided, other, jeans, shoes ], event_type: "casual",
      context: selection_context(measurements: { chest_cm: 94 }, avoided_colors: %w[red])
    )

    expect(outfit.top).to eq(avoided)
  end

  it "still returns a piece when every option is an avoided color" do
    red = create(:garment, :top, user:, formality: "casual", color_primary: "red", name: "Only Red")
    jeans = create(:garment, :bottom, user:, formality: "casual", color_primary: "black")
    shoes = create(:garment, :shoes, user:, formality: "casual", color_primary: "black")

    outfit = suggest(
      [ red, jeans, shoes ], event_type: "casual",
      context: selection_context(avoided_colors: %w[red])
    )

    expect(outfit.top).to eq(red)
  end

  it "drops the opposite department for a men's or women's wardrobe" do
    womens = create(:garment, :top, user:, formality: "casual", gender: "women", name: "Blouse")
    mens = create(:garment, :top, user:, formality: "casual", gender: "men", name: "Oxford")
    jeans = create(:garment, :bottom, user:, formality: "casual")
    shoes = create(:garment, :shoes, user:, formality: "casual")
    closet = [ womens, mens, jeans, shoes ]

    male = suggest(closet, event_type: "casual", context: selection_context(gender: "male"))
    female = suggest(closet, event_type: "casual", context: selection_context(gender: "female"))

    expect(male.top).to eq(mens)
    expect(female.top).to eq(womens)
  end

  it "does not stack a blazer on a structured jacket" do
    top = create(:garment, :top, user:, formality: "business", sub_category: "shirt", name: "Navy Suit, Jacket")
    blazer = create(:garment, user:, category: "outerwear", formality: "business", name: "Black Blazer")
    coat = create(:garment, user:, category: "outerwear", formality: "business", name: "Wool Coat")
    pants = create(:garment, :bottom, user:, formality: "business")
    shoes = create(:garment, :shoes, user:, formality: "business")

    outfit = suggest([ top, blazer, coat, pants, shoes ], event_type: "work_meeting", context: selection_context)

    expect(outfit.top).to eq(top)
    expect(outfit.outerwear).to eq(coat)
  end

  it "wears a business shirt under the blazer on every work day" do
    oxford = create(:garment, :top, user:, formality: "business", sub_category: "shirt", name: "White Oxford Shirt")
    pants = create(:garment, :bottom, user:, formality: "business", name: "Black Dress Pants")
    shoes = create(:garment, :shoes, user:, formality: "business", name: "Brown Loafers")
    events = Array.new(3) { |i| Data.define(:date, :event_type).new(date: Date.current + i, event_type: "work_meeting") }

    %w[outerwear top].each do |blazer_category|
      blazer = create(:garment, user:, category: blazer_category, formality: "business", sub_category: "blazer",
                      name: "Black Blazer")
      outfits = described_class.call(
        garments: [ oxford, blazer, pants, shoes ], events:, context: selection_context
      )

      expect(outfits.map(&:top)).to all(eq(oxford))
      expect(outfits.map(&:outerwear)).to all(eq(blazer))
    end
  end

  it "leaves the work top empty when the only shirt is a casual tee" do
    tee = create(:garment, :top, user:, formality: "casual", sub_category: "t_shirt", name: "White T-shirt")
    blazer = create(:garment, user:, category: "top", formality: "business", sub_category: "blazer", name: "Black Blazer")

    outfit = suggest([ tee, blazer ], event_type: "work_meeting", context: selection_context)

    expect(outfit.top).to be_nil
    expect(outfit.outerwear).to eq(blazer)
  end

  it "falls back to a dress when no top/bottom pair exists" do
    dress = create(:garment, user:, category: "dress", formality: "casual", name: "Sundress")
    shoes = create(:garment, :shoes, user:, formality: "casual")

    outfit = suggest([ dress, shoes ], event_type: "casual")

    expect(outfit.dress).to eq(dress)
    expect(outfit.top).to be_nil
    expect(outfit.bottom).to be_nil
  end

  it "gates the only jacket on event type and temperature without stubbing the pick" do
    tee = create(:garment, :top, user:, formality: "casual", name: "Striped T Shirt")
    shorts = create(:garment, :bottom, user:, formality: "casual", name: "Pink Shorts")
    jacket = create(:garment, :outerwear, user:, name: "Nehru jacket")
    closet = [ tee, shorts, jacket ]
    forecast = ->(temp_f) { { Date.current => { temp_f: } } }

    mild = forecast.call(72)
    expect(suggest(closet, event_type: "date_night", forecasts: mild).outerwear).to be_nil
    expect(suggest(closet, event_type: "none", forecasts: mild).outerwear).to be_nil
    expect(suggest(closet, event_type: "casual", forecasts: mild).outerwear).to eq(jacket)
    expect(suggest(closet, event_type: "work_meeting", forecasts: mild).outerwear).to eq(jacket)

    expect(suggest(closet, event_type: "date_night", forecasts: forecast.call(40)).outerwear).to be_nil
    expect(suggest(closet, event_type: "gym", forecasts: forecast.call(40)).outerwear).to be_nil
    expect(suggest(closet, event_type: "casual", forecasts: forecast.call(85)).outerwear).to be_nil
    expect(suggest(closet, event_type: "date_night", forecasts: forecast.call(60)).outerwear).to be_nil
    expect(suggest(closet, event_type: "casual", forecasts: forecast.call(80)).outerwear).to eq(jacket)
  end
end
