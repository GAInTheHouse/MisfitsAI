# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Navigation", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  describe "GET /wardrobe" do
    it "lists Shop in the phone bar, in the same order as the header" do
      get wardrobe_path

      expect(response).to have_http_status(:ok)
      bottom = nav_links(response.body, "md:hidden")
      header = nav_links(response.body, "md:flex")
      labels = %w[Wardrobe Shop Calendar Outfits Profile]

      expect(bottom.map(&:first)).to eq(labels)
      expect(header.map(&:first)).to eq(labels)
      expect(bottom.assoc("Shop").second).to eq(shop_recommendations_path)
      expect(header.assoc("Shop").second).to eq(shop_recommendations_path)
      expect(bottom.map(&:third)).to all(include("whitespace-nowrap"))
    end
  end

  describe "current_nav" do
    it "is :shop on shop paths and :wardrobe on the wardrobe" do
      expect(current_nav_for("/shop")).to eq(:shop)
      expect(current_nav_for("/shop/refresh")).to eq(:shop)
      expect(current_nav_for("/shop/1/click")).to eq(:shop)
      expect(current_nav_for("/shop/1/purchase")).to eq(:shop)
      expect(current_nav_for("/shop/1/dismiss")).to eq(:shop)
      expect(current_nav_for("/wardrobe")).to eq(:wardrobe)
      expect(current_nav_for("/shopping")).to be_nil

      get wardrobe_path
      expect(nav_links(response.body, "md:hidden").assoc("Wardrobe").third).to include("font-semibold")
      expect(nav_links(response.body, "md:hidden").assoc("Shop").third).not_to include("font-semibold")

      get shop_recommendations_path
      expect(response).to have_http_status(:ok)
      expect(nav_links(response.body, "md:hidden").assoc("Shop").third).to include("font-semibold")
      expect(nav_links(response.body, "md:flex").assoc("Shop").third).to include("font-semibold", "underline")
      expect(nav_links(response.body, "md:hidden").assoc("Wardrobe").third).not_to include("font-semibold")
    end
  end

  def nav_links(html, marker)
    nav = Nokogiri::HTML5(html).css("nav").find { |node| node["class"].to_s.split.include?(marker) }
    nav.css("a").map { |link| [ link.text.strip, link["href"], link["class"].to_s ] }
  end

  def current_nav_for(path)
    controller = ApplicationController.new
    controller.request = ActionDispatch::TestRequest.create("PATH_INFO" => path)
    controller.current_nav
  end
end
