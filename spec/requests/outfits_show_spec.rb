# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Outfit show and regenerate", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  it "shows one outfit with the on-me preview state" do
    plan = create(:week_plan, user:)
    top = create(:garment, :top, user:, name: "Crisp Tee")
    rec = create(:outfit_recommendation, week_plan: plan, top:, event_type: "casual")

    ClimateControl.modify(FEATURE_OUTFIT_PREVIEW: "true") do
      get outfit_path(rec)
    end

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Crisp Tee", "On Me", "Back to outfits")
  end

  it "refuses to regenerate until the closet can make an outfit" do
    expect(Planner::WeekPlanner).not_to receive(:generate!)

    post regenerate_outfits_path

    expect(response).to redirect_to(outfits_path)
    expect(flash[:alert]).to eq("Add at least one top and one bottom (or a dress) first.")
  end
end
