# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Public pages", type: :request do
  it "renders the privacy policy without the app layout" do
    get privacy_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("MisfitAI Privacy Policy")
    expect(response.body).not_to include("stylesheet")
  end

  it "renders the terms of service without the app layout" do
    get terms_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("MisfitAI Terms of Service")
    expect(response.body).not_to include("stylesheet")
  end
end
