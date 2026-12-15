# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Shop recommendations", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  it "shows the wardrobe sentence, distinct drawings, and a dated refresh time" do
    add_three_piece_closet

    post refresh_shop_recommendations_path
    follow_redirect!

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("You currently have no shoes in your wardrobe")
    expect(response.body).not_to include("shoes pieces")
    expect(response.body).to include("3 existing pieces")
    expect(response.body).not_to include("2 existing pieces")
    expect(response.body).to include('aria-label="Sneaker illustration"')
    expect(response.body).to include('aria-label="Loafer illustration"')
    expect(response.body).to include('aria-label="Blazer illustration"')
    expect(response.body).not_to include("/assets/placeholders/")
    expect(response.body).to match(/Last refreshed: [A-Z][a-z]{2} \d{1,2}, \d{4}, \d{1,2}:\d{2} [AP]M [A-Z]{2,4}/)
  end

  it "keeps a remote photo and falls back to that product's shape" do
    add_three_piece_closet
    Shopping::RecommendationBuilder.call(user: user)
    rec = user.purchase_recommendations.active.find_by!(gap_key: "white_sneakers")
    options = rec.options
    options[0]["image_url"] = "https://cdn.example.com/sneaker.jpg"
    rec.update!(options: options)

    get shop_recommendations_path

    expect(response.body).to include("https://cdn.example.com/sneaker.jpg")
    expect(response.body).to include('aria-label="Sneaker illustration"')
    expect(response.body).to include("this.nextElementSibling.classList.remove")
  end

  def add_three_piece_closet
    create(:garment, :top, user: user, name: "Tee", formality: "casual", sub_category: "tee", color_primary: "white")
    create(:garment, :bottom, user: user, name: "Shorts", formality: "casual", sub_category: "shorts", color_primary: "navy")
    create(:garment, :outerwear, user: user, name: "Nehru Jacket", formality: "casual", sub_category: "jacket", color_primary: "cream")
  end
end
