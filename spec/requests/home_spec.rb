# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Home", type: :request do
  it "renders the signed-out home page" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("misfit")
  end

  it "sends a signed-in user to the same place sign-in does" do
    user = create(:user, :onboarded)
    sign_in user

    get root_path

    expect(response).to redirect_to(wardrobe_path)
  end
end
