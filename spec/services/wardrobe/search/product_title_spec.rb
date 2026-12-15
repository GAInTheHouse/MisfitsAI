# frozen_string_literal: true

require "rails_helper"

RSpec.describe Wardrobe::Search::ProductTitle do
  let(:zalora) { "Buy COS COTTON OXFORD SHIRT 2026 Online | ZALORA Philippines" }
  let(:jcp) { "Stafford Coolmax All Season Ecomade Oxford Mens Regular Fit Stretch Fab…" }

  it "drops the retailer suffix, a leading Buy, and a trailing Online" do
    expect(described_class.clean(zalora)).to eq("COS COTTON OXFORD SHIRT 2026")
  end

  it "only drops the ellipsis from a truncated product name" do
    expect(described_class.clean(jcp))
      .to eq("Stafford Coolmax All Season Ecomade Oxford Mens Regular Fit Stretch Fab")
    expect(described_class.clean("Oxford shirt...")).to eq("Oxford shirt")
  end

  it "leaves ordinary titles, and a pipe suffix that names a garment" do
    expect(described_class.clean("Uniqlo Men's Oxford Shirt - White")).to eq("Uniqlo Men's Oxford Shirt - White")
    expect(described_class.clean("Levi's | 501 Jeans")).to eq("Levi's | 501 Jeans")
  end

  it "drops a retailer suffix whose short garment noun is only inside another word" do
    expect(described_class.clean("Wool Sweater | Desktop")).to eq("Wool Sweater")
  end

  it "is a no-op on a second pass" do
    [ zalora, jcp, "Uniqlo Men's Oxford Shirt - White", "Levi's | 501 Jeans", "Buy Online | ZALORA" ].each do |title|
      expect(described_class.clean(described_class.clean(title))).to eq(described_class.clean(title))
    end
  end

  it "falls back to the raw title when cleaning would leave it blank" do
    expect(described_class.clean("Buy Online | ZALORA")).to eq("Buy Online | ZALORA")
  end

  it "does not strip or unescape HTML" do
    title = %(Shirt"><script>alert(1)</script><img src=x onerror=alert(2)>)
    expect(described_class.clean(title)).to eq(title)
  end
end
