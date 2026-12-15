# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Laundry and Wear History", type: :request do
  let(:user) { create(:user) }
  before { sign_in user }

  it "tracks wears, laundry state, wash-all, and wear history page" do
    top = Garment.create!(user:, name: "Linen Shirt", category: "top", source: "manual", price_cents: 5000)
    bottom = Garment.create!(user:, name: "Tan Trousers", category: "bottom", source: "manual")
    outfit = OutfitRecommendation.create!(week_plan: create(:week_plan, user:), date: Date.current, event_type: "casual", top:, bottom:)

    patch wear_outfit_path(outfit)
    expect(top.reload).to be_in_laundry
    expect(top.cost_per_wear_cents).to eq(5000)
    expect(bottom.reload).to be_clean
    expect(flash[:notice]).to include("Linen Shirt is ready to wash after 1 wear")
    expect(flash[:notice]).to include("Tan Trousers is still clean (1 of 3)")

    patch wear_outfit_path(outfit)
    expect(top.reload).to be_clean
    expect(flash[:notice]).to include("Linen Shirt is clean again (0 of 1)")

    patch laundry_garment_path(top)
    get wear_history_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Linen Shirt")
    basket_id = %(id="#{ActionView::RecordIdentifier.dom_id(top)}")
    history_id = %(id="#{ActionView::RecordIdentifier.dom_id(top, :history)}")
    expect(response.body).to include(basket_id)
    expect(response.body).to include(history_id)
    expect(response.body.scan(basket_id).size).to eq(1)

    post wash_all_wardrobe_path
    expect(top.reload).to be_clean
  end

  it "explains an empty basket and each garment's wash limit" do
    create(:garment, :top, user:, name: "Oxford Shirt")
    create(:garment, :bottom, user:, name: "Wool Trousers")
    create(:garment, :outerwear, user:, name: "Rain Jacket")

    get wear_history_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Nothing in laundry")
    expect(response.body).to include("Oxford Shirt", "Wool Trousers", "Rain Jacket")
    expect(response.body).to include("0/1", "0/3", "0/6")
    expect(response.body).to include("wears since wash / wash limit")
    expect(response.body).not_to include("hamper")
    expect(response.body).to include("Laundry Basket (0)")
  end

  it "labels the wash limit on a wardrobe card" do
    create(:garment, :bottom, user:, name: "Tan Trousers")

    get wardrobe_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Clean · 0/3 until wash")
    expect(response.body).to include("0 wears")
  end
end
