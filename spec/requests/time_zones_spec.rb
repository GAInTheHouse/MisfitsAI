# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Time zone", type: :request do
  let(:user) { create(:user, :onboarded, time_zone: "America/New_York") }

  before { sign_in user }

  it "saves a known time zone" do
    patch time_zone_path, params: { time_zone: "Asia/Tokyo" }

    expect(response).to have_http_status(:ok)
    expect(user.reload.time_zone).to eq("Asia/Tokyo")
  end

  it "rejects an unknown time zone" do
    patch time_zone_path, params: { time_zone: "Not/AZone" }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(user.reload.time_zone).to eq("America/New_York")
  end
end
