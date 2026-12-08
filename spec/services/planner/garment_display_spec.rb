# frozen_string_literal: true

require "rails_helper"

RSpec.describe Planner::GarmentDisplay do
  it "leaves the name alone when it already includes the brand" do
    garment = build(:garment, brand: "Uniqlo", name: "Uniqlo Airism Tee")

    expect(described_class.display_name(garment)).to eq("Uniqlo Airism Tee")
  end

  it "prefixes a brand that is not already in the name" do
    garment = build(:garment, brand: "Uniqlo", name: "Airism Tee")

    expect(described_class.display_name(garment)).to eq("Uniqlo Airism Tee")
  end
end
