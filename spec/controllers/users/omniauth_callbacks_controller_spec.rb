# frozen_string_literal: true

require "rails_helper"

RSpec.describe Users::OmniauthCallbacksController, type: :controller do
  include Devise::Test::ControllerHelpers

  before do
    @request.env["devise.mapping"] = Devise.mappings[:user]
    sign_in create(:user, :onboarded)
  end

  # OmniAuth's test mode fills in a mock auth before a request spec reaches this action, so the
  # cancelled branch is exercised here, where the env can stay empty.
  it "sends a cancelled Google sign-in back to the root" do
    get :google_oauth2

    expect(response).to redirect_to(root_path)
    expect(flash[:alert]).to eq("Google sign-in was cancelled")
  end
end
