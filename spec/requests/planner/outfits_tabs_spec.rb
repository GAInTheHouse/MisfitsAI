# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Outfits day tabs", type: :request do
  let(:user) { create(:user, :onboarded) }

  before do
    sign_in user
    plan = Planner::WeekPlanner.ensure_week!(user: user)
    top = create(:garment, user: user, category: "top", name: "Crisp Tee",
                 formality: "casual", source: "manual", image_status: "placeholder")
    bottom = create(:garment, user: user, category: "bottom", name: "Dark Chinos",
                    formality: "casual", source: "manual", image_status: "placeholder")
    [ 0, 2 ].each do |offset|
      create(:outfit_recommendation,
             week_plan: plan,
             date: plan.week_start + offset,
             segment_index: 0,
             event_type: "casual",
             top: top,
             bottom: bottom)
    end
  end

  it "renders interactive day tabs with cursor-pointer, active state, and hint" do
    get outfits_path(day: 0)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Tap a day to see that day&apos;s outfits")
    expect(response.body).to include("cursor-pointer")
    expect(response.body).to include('aria-selected="true"')
    expect(response.body).to include('data-shared--tabs-index-param="2"')
  end
end
