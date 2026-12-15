# frozen_string_literal: true

require "rails_helper"

RSpec.describe Avatars::Prompts do
  it "tells Gemini how many garment images follow the portrait" do
    prompt = described_class.outfit_gemini(outfit_desc: "white tee (top), jeans (bottom)", n_garment_images: 2)

    expect(prompt).to include("white tee (top), jeans (bottom)", "next 2 image")
  end

  it "keeps both image prompts to the listed garments and forbids footwear when shoes are absent" do
    subject = described_class.outfit_subject(outfit_desc: "striped tee (top)", include_shoes: false)
    gemini = described_class.outfit_gemini(outfit_desc: "striped tee (top)", n_garment_images: 1, include_shoes: false)

    [ subject, gemini ].each do |prompt|
      expect(prompt).to include("striped tee (top)", "only the listed items")
      expect(prompt).to include("must not add shoes, bags, layers, or other clothing")
      expect(prompt).to include("No shoes are in the outfit. Do not add footwear.")
      expect(prompt).not_to include("a complete outfit")
    end
  end

  it "does not forbid footwear when the outfit includes shoes" do
    prompt = described_class.outfit_subject(outfit_desc: "loafers (shoes)", include_shoes: true)

    expect(prompt).to include("only the listed items", "loafers (shoes)")
    expect(prompt).not_to include("Do not add footwear")
  end
end
