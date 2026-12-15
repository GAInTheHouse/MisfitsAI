# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Week plan weather", type: :request do
  let(:user) { create(:user, :onboarded, time_zone: "America/New_York") }
  let(:reading) do
    { temp_f: 60, condition: "Rain", location: "New York", date: Date.new(2026, 12, 15), fallback: false }
  end

  before { sign_in user }

  it "shows the current conditions for the week" do
    allow(Planner::Weather).to receive(:current_for).and_return(reading)

    get week_plan_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Current conditions in New York · Rain · 60°F")
  end

  it "hides the sunny fallback" do
    allow(Planner::Weather).to receive(:current_for).and_return(
      temp_f: 72, condition: "Sunny", location: "New York", date: Date.current, fallback: true
    )

    get week_plan_path

    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("Sunny")
    expect(response.body).not_to include("Current conditions")
  end
end
