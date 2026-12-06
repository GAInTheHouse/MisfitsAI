# frozen_string_literal: true

require "rails_helper"

RSpec.describe Wardrobe::PhotoIntake::Dedupe do
  let(:user) { create(:user) }

  def item(name:, color: "navy", category: "top", pattern: nil, confidence: 0.9, **extra)
    { "name" => name, "category" => category, "color_primary" => color, "pattern" => pattern,
      "confidence" => confidence }.merge(extra)
  end

  it "keeps one copy of the same garment and the higher-confidence sighting" do
    low = item(name: "Navy Tee", confidence: 0.4, "source_blob_id" => "a")
    high = item(name: "Navy Tee", confidence: 0.95, "source_blob_id" => "b")
    other = item(name: "Olive Chinos", category: "bottom", color: "olive")

    kept = described_class.call([ low, other, high ], user: user)

    expect(kept.map { _1["name"] }).to contain_exactly("Navy Tee", "Olive Chinos")
    expect(kept.find { _1["name"] == "Navy Tee" }["source_blob_id"]).to eq("b")
  end

  it "keeps an owned garment when asked not to drop it" do
    create(:garment, user: user, name: "Navy Tee", category: "top", color_primary: "navy")

    kept = described_class.call([ item(name: "Navy Tee") ], user: user, drop_owned: false)

    expect(kept.map { _1["name"] }).to eq([ "Navy Tee" ])
  end

  it "drops a garment the wardrobe already has" do
    create(:garment, user: user, name: "Navy Tee", category: "top", color_primary: "navy")

    kept = described_class.call([ item(name: "Navy Tee"), item(name: "Olive Chinos", category: "bottom", color: "olive") ], user: user)

    expect(kept.map { _1["name"] }).to eq([ "Olive Chinos" ])
  end

  it "keeps two garments that share a color but not a name" do
    kept = described_class.call(
      [ item(name: "Navy Tee"), item(name: "Navy Overshirt") ],
      user: user
    )

    expect(kept.map { _1["name"] }).to contain_exactly("Navy Tee", "Navy Overshirt")
  end
end
