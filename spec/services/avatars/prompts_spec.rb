# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avatars::Prompts do
  it "tells Gemini how many garment images follow the portrait" do
    prompt = described_class.outfit_gemini(outfit_desc: "white tee (top), jeans (bottom)", n_garment_images: 2)

    expect(prompt).to include("white tee (top), jeans (bottom)", "next 2 image")
  end
end
