# frozen_string_literal: true

require "rails_helper"

RSpec.describe Profiles::MeasurementForm do
  let(:user) { create(:user) }
  let(:measurement) { user.build_body_measurement }

  def submit(params)
    described_class.new(measurement:, params:).tap(&:save)
  end

  describe "imperial input (issue #57)" do
    it "stores cm/kg and the chosen system" do
      form = submit("measurement_system" => "imperial", "height_ft" => "5", "height_in" => "10",
                    "weight_lb" => "165", "chest_in" => "40", "waist_in" => "32.5", "hips_in" => "", "inseam_in" => "31")

      expect(form.errors).to be_empty
      expect(measurement.reload).to have_attributes(
        measurement_system: "imperial", height_cm: BigDecimal("177.8"), weight_kg: BigDecimal("74.84"),
        chest_cm: BigDecimal("101.6"), waist_cm: BigDecimal("82.55"), hips_cm: nil, inseam_cm: BigDecimal("78.74")
      )
    end

    it "shows the same imperial values after saving, without drift" do
      submit("measurement_system" => "imperial", "height_ft" => "6", "height_in" => "1.5", "weight_lb" => "165",
             "chest_in" => "38.5")
      values = described_class.new(measurement: measurement.reload).values("imperial")
      expect(values).to include("height_ft" => "6", "height_in" => "1.5", "weight_lb" => "165", "chest_in" => "38.5")
    end

    it "accepts a height given only in feet" do
      submit("measurement_system" => "imperial", "height_ft" => "6")
      expect(measurement.reload.height_cm).to eq(BigDecimal("182.88"))
    end

    it "explains ranges in imperial units" do
      form = submit("measurement_system" => "imperial", "height_ft" => "9", "weight_lb" => "20", "inseam_in" => "60")
      expect(form.errors.full_messages).to contain_exactly(
        "Height must be between 1 ft 8 in and 8 ft 2 in",
        "Weight must be between 44 and 661 lb",
        "Inseam must be between 12 and 47 in"
      )
      expect(measurement).not_to be_persisted
    end

    it "keeps what the user typed after a failed save" do
      form = submit("measurement_system" => "imperial", "height_ft" => "5", "height_in" => "10", "weight_lb" => "abc")
      expect(form.errors.full_messages).to eq([ "Weight must be a number" ])
      expect(form.values("imperial")).to include("height_ft" => "5", "height_in" => "10", "weight_lb" => "abc")
    end
  end

  describe "metric input" do
    it "stores the values as entered, and clears blanks" do
      measurement.update!(chest_cm: 95)
      submit("measurement_system" => "metric", "height_cm" => "170", "weight_kg" => "65.5", "chest_cm" => "")
      expect(measurement.reload).to have_attributes(height_cm: 170, weight_kg: BigDecimal("65.5"), chest_cm: nil,
                                                    measurement_system: "metric")
    end

    it "explains ranges in metric units and rejects negatives" do
      form = submit("measurement_system" => "metric", "height_cm" => "400", "weight_kg" => "-5")
      expect(form.errors.full_messages).to include("Height must be between 50 and 250 cm", "Weight can't be negative")
    end
  end

  describe "display" do
    it "shows saved metric values in either system" do
      measurement.update!(height_cm: 180, weight_kg: 80, waist_cm: 81.28)
      form = described_class.new(measurement:)
      expect(form.system).to eq("metric")
      expect(form.values("metric")).to include("height_cm" => "180", "weight_kg" => "80", "waist_cm" => "81.3")
      expect(form.values("imperial")).to include("height_ft" => "5", "height_in" => "10.9", "weight_lb" => "176.4",
                                                 "waist_in" => "32", "chest_in" => "")
    end

    it "falls back to the saved system when the submitted one is unknown" do
      measurement.measurement_system = "imperial"
      expect(described_class.new(measurement:, params: { "measurement_system" => "lunar" }).system).to eq("imperial")
    end
  end
end
