# frozen_string_literal: true

require "rails_helper"

RSpec.describe Planner::LimitedWardrobeNote do
  let(:user) { create(:user) }
  let(:tee) { create(:garment, :top, user:, formality: "casual", name: "Striped T Shirt") }
  let(:shorts) { create(:garment, :bottom, user:, formality: "casual", name: "Pink Shorts") }
  let(:jacket) { create(:garment, :outerwear, user:, name: "Nehru jacket") }

  def outfit(**attrs)
    OutfitRecommendation.new(**attrs)
  end

  def note(garments: [ tee, shorts, jacket ], recommendations:, gender: nil)
    described_class.call(garments:, recommendations:, gender:)
  end

  it "names the pieces that repeat and explains a jacket the week left off" do
    result = note(recommendations: [
      outfit(top: tee, bottom: shorts, event_type: "none"),
      outfit(top: tee, bottom: shorts, event_type: "date_night")
    ])

    expect(result.title).to eq("Limited wardrobe — expect repeats")
    expect(result.body).to include(
      "Your only top and bottom — Striped T Shirt and Pink Shorts — are in every outfit this week."
    )
    expect(result.body).to include("Your Nehru jacket is not in these outfits.")
    expect(result.body).to include("A jacket is added for work meetings and casual days")
    expect(result.body).to include("date night, the gym, and days with no major event")
    expect(result.body).to include("hotter than #{Planner::RecommendationEngine::HOT_OUTERWEAR_ABOVE_F}°F")
    expect(result.body).not_to include("colder than")
    expect(result.body).not_to include("will appear every day")
    expect(result.body).not_to match(/never includes a jacket|date night never/i)
  end

  it "mentions heat when a work week leaves the only jacket off" do
    result = note(recommendations: [
      outfit(top: tee, bottom: shorts, event_type: "work_meeting"),
      outfit(top: tee, bottom: shorts, event_type: "casual")
    ])

    expect(result.body).to include("Your Nehru jacket is not in these outfits.")
    expect(result.body).to include("hotter than #{Planner::RecommendationEngine::HOT_OUTERWEAR_ABOVE_F}°F")
    expect(result.body).to include("work meetings")
    expect(result.body).not_to include("will appear every day")
  end

  it "says the jacket repeats when every outfit includes it" do
    result = note(recommendations: [
      outfit(top: tee, bottom: shorts, outerwear: jacket, event_type: "work_meeting"),
      outfit(top: tee, bottom: shorts, outerwear: jacket, event_type: "casual")
    ])

    expect(result.title).to eq("Limited wardrobe — expect repeats")
    expect(result.body).to eq(
      "Your only top, bottom, and outerwear piece — Striped T Shirt, Pink Shorts, and Nehru jacket — " \
      "are in every outfit this week."
    )
    expect(result.body).not_to include("not in these outfits")
  end

  it "does not promise repeats when the only singleton was left off" do
    other_top = create(:garment, :top, user:, name: "Second Tee")
    other_bottom = create(:garment, :bottom, user:, name: "Other Shorts")
    result = note(
      garments: [ tee, other_top, shorts, other_bottom, jacket ],
      recommendations: [
        outfit(top: tee, bottom: shorts, event_type: "none"),
        outfit(top: other_top, bottom: other_bottom, event_type: "date_night")
      ]
    )

    expect(result.repeats?).to be(false)
    expect(result.title).to be_nil
    expect(result.body).to include("Your Nehru jacket is not in these outfits.")
    expect(result.body).not_to include("every outfit this week")
    expect(result.body).not_to include("expect repeats")
  end

  it "counts each segment, so a jacket on only one block is not a repeat" do
    day = Date.new(2026, 12, 14)
    result = note(recommendations: [
      outfit(date: day, segment_index: 0, top: tee, bottom: shorts, outerwear: jacket, event_type: "casual"),
      outfit(date: day, segment_index: 1, top: tee, bottom: shorts, event_type: "date_night")
    ])

    expect(result.body).to include(
      "Your only top and bottom — Striped T Shirt and Pink Shorts — are in every outfit this week."
    )
    expect(result.body).to include("Your Nehru jacket is not in these outfits.")
    expect(result.body).not_to include("outerwear piece — Nehru jacket")
  end

  it "describes an opposite-gender singleton as unused rather than repeating" do
    jacket.update!(gender: "women")
    result = note(
      recommendations: [ outfit(top: tee, bottom: shorts, event_type: "casual") ],
      gender: "male"
    )

    expect(result.body).to include(
      "Your only top and bottom — Striped T Shirt and Pink Shorts — are in every outfit this week."
    )
    expect(result.body).to include("Your Nehru jacket is not in these outfits.")
    expect(result.body).not_to include("outerwear piece")
    expect(result.body).not_to include("colder than")
  end

  it "does not call a singleton a repeat when another outfit skips it" do
    dress = create(:garment, user:, category: "dress", name: "Black Dress")
    result = note(
      garments: [ tee, shorts, dress ],
      recommendations: [
        outfit(top: tee, bottom: shorts, event_type: "casual"),
        outfit(dress:, event_type: "date_night")
      ]
    )

    expect(result.title).to be_nil
    expect(result.body).to include("Your only top — Striped T Shirt — is not in every outfit this week.")
    expect(result.body).to include("Your only bottom — Pink Shorts — is not in every outfit this week.")
    expect(result.body).not_to include("are in every outfit")
  end

  it "says nothing when no slot is a singleton" do
    other_top = create(:garment, :top, user:, name: "Second Tee")
    other_bottom = create(:garment, :bottom, user:, name: "Other Shorts")

    expect(note(
      garments: [ tee, other_top, shorts, other_bottom ],
      recommendations: [
        outfit(top: tee, bottom: shorts),
        outfit(top: other_top, bottom: other_bottom)
      ]
    )).to be_nil
  end

  it "says nothing when the week has no outfits" do
    expect(note(recommendations: [])).to be_nil
  end
end
