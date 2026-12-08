# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Profile body measurements (issue #57)", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  def patch_measurements(attrs)
    patch measurements_path, params: { body_measurement: attrs }, as: :turbo_stream
  end

  def html = Nokogiri::HTML(response.body.gsub(%r{</?template>}, ""))

  it "saves imperial input as cm/kg and shows it back in imperial" do
    patch_measurements(measurement_system: "imperial", height_ft: "5", height_in: "10", weight_lb: "165")
    expect(user.reload.body_measurement).to have_attributes(measurement_system: "imperial", height_cm: BigDecimal("177.8"),
                                                            weight_kg: BigDecimal("74.84"))
    expect(html.at_css("#height_ft")["value"]).to eq("5")
    expect(html.at_css("#weight_lb")["value"]).to eq("165")
    expect(html.at_css("#weight_lb").key?("disabled")).to be(false)
    expect(html.at_css("#weight_kg").key?("disabled")).to be(true)
    expect(html.at_css("#measurement_system_imperial").key?("checked")).to be(true)
  end

  it "still saves metric input" do
    patch_measurements(measurement_system: "metric", height_cm: "170", weight_kg: "65")
    expect(user.reload.body_measurement).to have_attributes(measurement_system: "metric", height_cm: 170, weight_kg: 65)
  end

  it "shows range errors in the submitted unit and keeps the typed values" do
    patch_measurements(measurement_system: "imperial", weight_lb: "900")
    expect(user.reload.body_measurement).to be_nil
    expect(html.text).to include("Weight must be between 44 and 661 lb")
    expect(html.at_css("#weight_lb")["value"]).to eq("900")
  end

  it "redirects an HTML save back to the profile" do
    patch measurements_path, params: { body_measurement: { measurement_system: "metric", height_cm: "170", weight_kg: "65" } }

    expect(response).to redirect_to(profile_path)
    expect(flash[:notice]).to eq("Saved")
    expect(user.reload.body_measurement).to have_attributes(height_cm: 170, weight_kg: 65)
  end

  it "re-renders the profile when an HTML save is invalid" do
    patch measurements_path, params: { body_measurement: { measurement_system: "imperial", weight_lb: "900" } }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.body).to include("Profile", "Weight must be between 44 and 661 lb")
    expect(user.reload.body_measurement).to be_nil
  end

  it "renders the profile in the saved system" do
    user.create_body_measurement!(height_cm: 180, measurement_system: "imperial")
    get profile_path
    expect(html.at_css("[data-system=imperial]").key?("hidden")).to be(false)
    expect(html.at_css("[data-system=metric]").key?("hidden")).to be(true)
    expect(html.at_css("#height_ft")["value"]).to eq("5")
    expect(html.at_css("#height_in")["value"]).to eq("10.9")
  end
end
