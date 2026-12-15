# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Weather API", type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:user) { create(:user, :onboarded, time_zone: "America/New_York") }
  let(:forecast) { { temp_f: 55, condition: "Clouds", location: "New York" } }

  before { sign_in user }

  it "returns a forecast for the default city from the user's time zone" do
    allow(Planner::Weather).to receive(:forecast_for).with(location: "New York", date: Date.current).and_return(forecast)

    get "/weather", as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include("temp_f" => 55, "condition" => "Clouds")
  end

  it "honors an explicit location" do
    allow(Planner::Weather).to receive(:forecast_for).with(location: "Boston", date: Date.current).and_return(forecast.merge(location: "Boston"))

    get "/weather", params: { location: "Boston" }, as: :json

    expect(Planner::Weather).to have_received(:forecast_for).with(location: "Boston", date: Date.current)
  end

  it "parses a valid date and falls back to today when the date is invalid" do
    travel_to Date.new(2026, 3, 10) do
      allow(Planner::Weather).to receive(:forecast_for).and_return(forecast)

      get "/weather", params: { date: "2026-03-12" }, as: :json
      expect(Planner::Weather).to have_received(:forecast_for).with(hash_including(date: Date.new(2026, 3, 12)))

      get "/weather", params: { date: "not-a-date" }, as: :json
      expect(Planner::Weather).to have_received(:forecast_for).with(hash_including(date: Date.current))
    end
  end

  it "renders an HTML page inside the app layout" do
    reading = {
      temp_f: 60, condition: "Rain", location: "New York", date: Date.new(2026, 12, 15), fallback: false
    }
    allow(Planner::Weather).to receive(:forecast_for).and_return(reading)

    get "/weather"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("text/html")
    expect(response.body).to include("<nav", "Current conditions in New York", "Rain", "60", "2026-12-15")
    expect(response.body).to include(%(href="#{week_plan_path}"), %(href="#{outfits_path}"))
    expect(response.body.lstrip).not_to start_with("{")
  end

  it "returns the forecast fields as JSON when asked" do
    reading = {
      temp_f: 60, condition: "Rain", location: "New York", date: Date.new(2026, 12, 15), fallback: false
    }
    allow(Planner::Weather).to receive(:forecast_for).and_return(reading)

    get "/weather", as: :json

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to include(
      "temp_f" => 60, "condition" => "Rain", "location" => "New York", "date" => "2026-12-15"
    )
  end
end
