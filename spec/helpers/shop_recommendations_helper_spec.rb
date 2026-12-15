# frozen_string_literal: true

require "rails_helper"

RSpec.describe ShopRecommendationsHelper, type: :helper do
  describe "#shop_item_svg" do
    it "draws a sneaker differently from a loafer and names each one" do
      sneaker = helper.shop_item_svg("sneaker")
      loafer = helper.shop_item_svg("loafer")

      expect(sneaker).not_to eq(loafer)
      expect(sneaker).to include('aria-label="Sneaker illustration"')
      expect(loafer).to include('aria-label="Loafer illustration"')
      expect(sneaker).to include("V140")
      expect(loafer).not_to include("V140")
    end

    it "draws a belt differently from a watch and names each one" do
      belt = helper.shop_item_svg("belt")
      watch = helper.shop_item_svg("watch")

      expect(belt).not_to eq(watch)
      expect(belt).to include('aria-label="Belt illustration"')
      expect(watch).to include('aria-label="Watch illustration"')
      expect(watch).to include('r="34"')
      expect(belt).not_to include('r="34"')
    end

    it "resolves a saved product name to its shape when the option has no shape key" do
      sneaker = helper.shop_option_svg({ "name" => "Campo Chromefree Leather Sneaker" }, "shoes")
      loafer = helper.shop_option_svg({ "name" => "Pinch Penny Loafer" }, "shoes")
      belt = helper.shop_option_svg({ "name" => "Classic Smooth Leather Dress Belt" }, "accessory")
      watch = helper.shop_option_svg({ "name" => "Marlin Minimalist Leather Watch" }, "accessory")

      expect(sneaker).to include('aria-label="Sneaker illustration"')
      expect(loafer).to include('aria-label="Loafer illustration"')
      expect(belt).to include('aria-label="Belt illustration"')
      expect(watch).to include('aria-label="Watch illustration"')
      expect(sneaker).not_to eq(loafer)
      expect(belt).not_to eq(watch)
    end
  end
end
