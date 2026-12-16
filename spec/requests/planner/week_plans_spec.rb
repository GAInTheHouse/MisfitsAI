# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Week plan", type: :request do
  let(:user) { create(:user, :onboarded) }

  before do
    sign_in user
    allow(Planner::Weather).to receive(:forecast_for).and_return(
      { temp_f: 72, condition: "Sunny", location: "New York", date: Date.current }
    )
  end

  it "names the in-flight Generate outfits action and leaves the other buttons idle" do
    get week_plan_path

    expect(response).to have_http_status(:ok)
    doc = Nokogiri::HTML5(response.body)
    button = doc.at_css(".generate-outfits button")
    expect(button.text.squish).to eq("Generate outfits")
    expect(button["data-turbo-submits-with"]).to eq("Generating your week…")

    status = doc.at_css(".generate-outfits .generate-outfits-status")
    expect(status).to be_present
    expect(status.text).to include("Generating your week…")
    expect(button.at_css(".generate-outfits-status")).to be_nil

    labeled = doc.css("button[data-turbo-submits-with]")
    expect(labeled.map { |node| node.text.squish }).to eq([ "Generate outfits" ])
  end
end
