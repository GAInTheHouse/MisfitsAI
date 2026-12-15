# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Friendly 404", type: :request do
  # Test leaves detailed exceptions on, which makes DebugExceptions swallow
  # RoutingError before exceptions_app runs. These examples only turn that off.
  around do |example|
    detailed = Rails.application.env_config["action_dispatch.show_detailed_exceptions"]
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = false
    example.run
  ensure
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = detailed
  end

  it "shows the signed-out layout and a home link for an unknown page" do
    get "/this-page-does-not-exist"

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("misfitAI")
    expect(response.body).to include("This page is not here.")
    expect(response.body).to include('href="/"')
    expect(response.body).to include(">Home<")
    expect(response.body).not_to include("Sign out")
    expect(response.body).not_to include("application owner")
  end

  it "shows the signed-in layout and a Wardrobe link for an unknown page" do
    sign_in create(:user, :onboarded)

    get "/this-page-does-not-exist"

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("This page is not here.")
    expect(response.body).to include(%(href="#{wardrobe_path}"))
    expect(response.body).to include("Wardrobe")
    expect(response.body).to include("Sign out")
    expect(response.body).not_to include("application owner")
  end

  it "uses the same page for another user's garment and does not show their data" do
    owner = create(:user, :onboarded, email: "owner-secret@example.com")
    garment = create(:garment, user: owner, name: "Secret velvet jacket")
    sign_in create(:user, :onboarded)

    get edit_garment_path(garment)

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("This page is not here.")
    expect(response.body).to include(%(href="#{wardrobe_path}"))
    expect(response.body).not_to include("Secret velvet jacket")
    expect(response.body).not_to include("owner-secret@example.com")
    expect(response.body).not_to include("application owner")
  end

  it "leaves JSON 404s on the public exceptions body" do
    get "/this-page-does-not-exist", headers: { "Accept" => "application/json" }

    expect(response).to have_http_status(:not_found)
    expect(response.media_type).to eq("application/json")
    expect(response.parsed_body).to eq("status" => 404, "error" => "Not Found")
    expect(response.body).not_to include("misfitAI")
    expect(response.body).not_to include("This page is not here.")
  end

  it "keeps a forged form token on the static 422 page" do
    ActionController::Base.allow_forgery_protection = true
    user = create(:user, :onboarded)
    sign_in user
    garment = create(:garment, user: user)

    patch hide_garment_path(garment), params: { authenticity_token: "forged" }

    expect(response).to have_http_status(422)
    expect(response.body).to include("The change you wanted was rejected.")
    expect(response.body).to include("application owner")
    expect(response.body).not_to include("This page is not here.")
    expect(garment.reload.hidden_from_recommendations).to be(false)
  ensure
    ActionController::Base.allow_forgery_protection = false
  end
end
