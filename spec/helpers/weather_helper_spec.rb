# frozen_string_literal: true

require "rails_helper"

RSpec.describe WeatherHelper, type: :helper do
  let(:shorts) { instance_double(Garment, category: "bottom", sub_category: "Shorts", name: "Pink Shorts") }
  let(:rain_60) { { temp_f: 60, condition: "Rain", location: "New York", fallback: false } }

  def weather_note(bottom: shorts, forecast: rain_60)
    helper.shorts_weather_note(bottom:, forecast:)
  end

  it "notes shorts in the rain at 60°F" do
    expect(weather_note).to eq("Rain, 60°F — shorts are a light pick for this weather.")
  end

  it "notes shorts in the rain even when it is warmer than 60°F" do
    expect(weather_note(forecast: rain_60.merge(temp_f: 70))).to eq(
      "Rain, 70°F — shorts are a light pick for this weather."
    )
  end

  it "notes shorts on a clear day at 60°F" do
    expect(weather_note(forecast: rain_60.merge(condition: "Clear"))).to eq(
      "Clear, 60°F — shorts are a light pick for this weather."
    )
  end

  it "says nothing for shorts on a clear day above 60°F" do
    expect(weather_note(forecast: rain_60.merge(condition: "Clear", temp_f: 61))).to be_nil
  end

  it "says nothing for chinos in the rain" do
    chinos = instance_double(Garment, category: "bottom", sub_category: "chinos", name: "Dark Chinos")
    expect(weather_note(bottom: chinos)).to be_nil
  end

  it "notes a bottom named shorts even when the subcategory is something else" do
    named = instance_double(Garment, category: "bottom", sub_category: "chinos", name: "Pink Shorts")
    expect(weather_note(bottom: named)).to eq("Rain, 60°F — shorts are a light pick for this weather.")
  end

  it "says nothing for the sunny fallback" do
    expect(weather_note(forecast: rain_60.merge(fallback: true))).to be_nil
  end

  it "says nothing for a top named short sleeve tee" do
    tee = instance_double(Garment, category: "top", sub_category: "tee", name: "short sleeve tee")
    expect(weather_note(bottom: tee)).to be_nil
  end

  it "says nothing when no forecast was loaded" do
    expect(weather_note(forecast: nil)).to be_nil
  end

  it "says nothing when the temperature is missing and it is not raining" do
    expect(weather_note(forecast: { condition: "Clear", fallback: false })).to be_nil
  end
end
