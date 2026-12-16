# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Home", type: :request do
  it "renders the signed-out home page" do
    get root_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Plan the week in clothes you already own.")
    expect(response.body).to include(
      "Build your wardrobe",
      "Dress the week",
      "Check the weather",
      "Know what to wash",
      "Shop the gaps",
      "Set your style"
    )
    expect(response.body).to include("Create account", "Sign in", "Continue with Google")
  end

  it "sends a signed-in user to the same place sign-in does" do
    user = create(:user, :onboarded)
    sign_in user

    get root_path

    expect(response).to redirect_to(wardrobe_path)
  end
end
