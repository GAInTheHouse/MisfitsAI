# frozen_string_literal: true

require "rails_helper"
require Rails.root.join("db/migrate/20261215010000_recategorize_blazers_as_outerwear")

RSpec.describe RecategorizeBlazersAsOuterwear do
  let(:user) { create(:user) }

  it "moves blazers stored as tops to outerwear and leaves other garments alone" do
    by_subcategory = create(:garment, user:, category: "top", sub_category: "blazer", name: "Navy Jacket",
                            laundry_status: "in_laundry", wears_since_wash: 2)
    by_name = create(:garment, user:, category: "top", sub_category: "shirt", name: "Black Blazer",
                     laundry_status: "clean", wears_since_wash: 1)
    tee = create(:garment, user:, category: "top", sub_category: "t_shirt", name: "White T-shirt")
    jacket = create(:garment, user:, category: "outerwear", sub_category: "jacket", name: "Denim Jacket")
    jacket_updated_at = jacket.updated_at

    described_class.new.up

    expect(by_subcategory.reload).to have_attributes(category: "outerwear", laundry_status: "in_laundry", wears_since_wash: 2)
    expect(by_name.reload.category).to eq("outerwear")
    expect(tee.reload.category).to eq("top")
    expect(jacket.reload).to have_attributes(category: "outerwear", updated_at: jacket_updated_at)
  end
end
