# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Onboarding navigation gate", type: :request do
  include ActiveJob::TestHelper

  describe "while onboarding is on and unfinished" do
    let(:user) { create(:user, :onboarded_step_5) }

    around { |example| with_env("FEATURE_ONBOARDING" => "true") { example.run } }

    before { sign_in user }

    {
      "/shop" => "Shop",
      "/week_plan" => "Calendar",
      "/outfits" => "Outfits",
      "/wear_history" => "Laundry"
    }.each do |path, section|
      it "keeps GET #{path} on that URL and explains the lock" do
        expect(Shopping::RecommendationBuilder).not_to receive(:call)
        expect(Planner::WeekPlanner).not_to receive(:ensure_week!)

        expect { get path }.not_to have_enqueued_job

        expect(response).to have_http_status(:ok)
        expect(response).not_to be_redirect
        expect(PurchaseRecommendation.count).to eq(0)
        expect(WeekPlan.count).to eq(0)
        expect(response.body).to include("Finish your first week to open #{section}.")
        expect(response.body).to include(%(href="#{onboarding_path}"))
        expect(response.body).to include("Continue")
        expect(response.body).not_to include("Your first week of outfits")
      end
    end

    it "selects Shop on the locked shop page and not Profile" do
      get shop_recommendations_path

      expect_only_header(:shop)
    end

    it "selects Calendar on the locked week plan and not Profile" do
      get week_plan_path

      expect_only_header(:calendar)
    end

    it "selects Outfits on the locked outfits page and not Profile" do
      get outfits_path

      expect_only_header(:outfits)
    end

    it "selects nothing in the header for locked laundry" do
      get wear_history_path

      expect_only_header(nil)
    end

    it "does not sync a calendar or open a week from the locked week plan" do
      expect(Planner::WeekPlanner).not_to receive(:ensure_week!)

      expect { get week_plan_path(sync: 1) }.not_to have_enqueued_job(Planner::SyncCalendarJob)

      expect(WeekPlan.count).to eq(0)
      expect(response.body).to include("Finish your first week to open Calendar.")
    end

    it "does not underline Profile on the onboarding page" do
      get onboarding_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Step 6 of 6")
      expect(response.body).to include("Your first week of outfits")
      expect_only_header(nil)
    end

    it "still selects Profile and still opens the wardrobe" do
      get profile_path
      expect_header_selected(profile_path)

      get wardrobe_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include(%(href="#{wear_history_path}"))
      expect(response.body).to include("0 items")
      expect(response.body).not_to include("Finish your first week")
      expect(response.body).not_to include("Finish setup to open")
      expect_header_selected(wardrobe_path)
    end

    it "asks an earlier step to finish setup instead of the first week" do
      user.update!(onboarding_step: 2)

      get week_plan_path

      expect(response.body).to include("Finish setup to open Calendar.")
      expect(response.body).not_to include("first week")
    end

    it "redirects a laundry update back with the lock message and does not change the garment" do
      garment = create(:garment, user: user, laundry_status: "clean")

      expect {
        patch laundry_garment_path(garment), headers: { "HTTP_REFERER" => wear_history_url }
      }.not_to change { garment.reload.laundry_status }

      expect(response).to redirect_to(wear_history_path)
      expect(response).not_to redirect_to(onboarding_path)
      expect(flash[:alert]).to eq("Finish your first week to open Laundry.")
    end

    it "redirects shop refresh to the wardrobe fallback without building recommendations" do
      expect(Shopping::RecommendationBuilder).not_to receive(:call)

      expect {
        post refresh_shop_recommendations_path
      }.not_to change(PurchaseRecommendation, :count)

      expect(response).to redirect_to(wardrobe_path)
      expect(response).not_to redirect_to(onboarding_path)
      expect(flash[:alert]).to eq("Finish your first week to open Shop.")
    end

    it "follows a Turbo laundry post back to the wardrobe instead of rendering the lock page" do
      garment = create(:garment, user: user, laundry_status: "clean")

      patch laundry_garment_path(garment), as: :turbo_stream

      expect(response).to redirect_to(wardrobe_path)
      expect(flash[:alert]).to eq("Finish your first week to open Laundry.")
      expect(garment.reload).to be_clean
    end

    it "refuses JSON without redirecting" do
      get shop_recommendations_path, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response).not_to be_redirect
      expect(response.parsed_body["error"]).to eq("Finish your first week to open Shop.")
      expect(PurchaseRecommendation.count).to eq(0)
    end

    it "answers HEAD without running the shop builder" do
      expect(Shopping::RecommendationBuilder).not_to receive(:call)

      head shop_recommendations_path

      expect(response).to have_http_status(:ok)
      expect(response).not_to be_redirect
      expect(PurchaseRecommendation.count).to eq(0)
    end
  end

  describe "after onboarding is complete" do
    let(:user) { create(:user, :onboarded) }

    around { |example| with_env("FEATURE_ONBOARDING" => "true") { example.run } }

    before { sign_in user }

    it "opens the real shop and outfits pages" do
      get shop_recommendations_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Shop to Complete Your Wardrobe")
      expect(response.body).not_to include("Finish your first week")
      expect(response.body).not_to include("Finish setup to open")

      get outfits_path

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Your Outfits")
      expect(response.body).not_to include("Finish your first week")
      expect(response.body).not_to include("Finish setup to open")
    end
  end

  describe "when the onboarding flag is off" do
    let(:user) { create(:user, :onboarded_step_5) }

    before { sign_in user }

    it "does not lock an unfinished user" do
      with_env("FEATURE_ONBOARDING" => nil) do
        get shop_recommendations_path
      end

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Shop to Complete Your Wardrobe")
      expect(response.body).not_to include("Finish your first week")
      expect(response.body).not_to include("Finish setup to open")
    end
  end

  def header_classes(path)
    link = Nokogiri::HTML.parse(response.body).at_css(%(header nav a[href="#{path}"]))
    expect(link).not_to be_nil
    link["class"].to_s.split
  end

  def expect_header_selected(path)
    expect(header_classes(path)).to include("font-semibold", "underline")
  end

  def expect_header_unselected(path)
    expect(header_classes(path)).not_to include("font-semibold")
  end

  def expect_only_header(key)
    {
      wardrobe: wardrobe_path,
      shop: shop_recommendations_path,
      calendar: week_plan_path,
      outfits: outfits_path,
      profile: profile_path
    }.each do |nav_key, path|
      if key == nav_key
        expect_header_selected(path)
      else
        expect_header_unselected(path)
      end
    end
  end
end
