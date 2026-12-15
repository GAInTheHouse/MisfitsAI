# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Sessions", type: :request do
  before { Rack::Attack.reset! }

  it "re-renders a failed sign-in as an alert and keeps the email" do
    user = create(:user, :onboarded)

    post user_session_path, params: { user: { email: user.email, password: "wrong-password" } }

    expect(response).to have_http_status(:unprocessable_content)
    html = Nokogiri::HTML5(response.body)
    expect(html.at_css("#flash [role=alert]").text).to include("Invalid email or password.")
    expect(html.at_css("input#user_email")["value"]).to eq(user.email)
    expect(html.at_css("#error_explanation")).to be_nil
  end

  it "announces a successful sign-in on the wardrobe page" do
    user = create(:user, :onboarded)

    post user_session_path, params: { user: { email: user.email, password: "password123" } }

    expect(response).to have_http_status(:see_other)
    follow_redirect!
    expect(Nokogiri::HTML5(response.body).at_css("#flash [role=status]").text).to include("Signed in successfully.")
  end
end
