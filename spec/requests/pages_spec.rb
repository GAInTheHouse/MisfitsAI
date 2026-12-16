# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Public pages", type: :request do
  {
    privacy: {
      heading: "Privacy Policy",
      title: "Privacy Policy · misfitAI",
      brand: "misfitAI (“we”, “us”) is an AI wardrobe planner."
    },
    terms: {
      heading: "Terms of Service",
      title: "Terms of Service · misfitAI",
      brand: "By using misfitAI"
    }
  }.each do |page, copy|
    describe "GET /#{page}" do
      let(:path) { public_send(:"#{page}_path") }

      it "renders in the app layout for a signed-out visitor, with a way back" do
        get path

        expect(response).to have_http_status(:ok)
        expect(response.body).to match(%r{<h1[^>]*>#{copy[:heading]}</h1>})
        expect(response.body).to include("misfitai2000@gmail.com")
        expect(response.body).to include("<title>#{copy[:title]}</title>")
        expect(response.body).to include(copy[:brand])
        expect(response.body).not_to include("MisfitAI")
        expect(response.body).to match(%r{<a[^>]*href="#{Regexp.escape(root_path)}"[^>]*>Back to Welcome</a>})
        expect(response.body).to match(%r{<a[^>]*href="#{Regexp.escape(new_user_session_path)}"[^>]*>Sign in</a>})
        expect(response.body).to include("stylesheet")
        expect(response.body).not_to include("Sign out")
        expect(response.body.scan(/<!DOCTYPE/i).size).to eq(1)
      end

      it "keeps the signed-in header and a Home link after onboarding" do
        sign_in create(:user, :onboarded)

        get path

        expect(response).to have_http_status(:ok)
        expect(response).not_to be_redirect
        expect(response.body).to include("Sign out")
        expect(response.body).to include("Wardrobe")
        expect(response.body).to match(%r{<a[^>]*href="#{Regexp.escape(root_path)}"[^>]*>Home</a>})
        expect(response.body).to match(%r{<h1[^>]*>#{copy[:heading]}</h1>})
        expect(response.body).to include("misfitai2000@gmail.com")
      end

      it "stays reachable for a signed-in user who has not finished onboarding" do
        allow(Feature).to receive(:enabled?).and_call_original
        allow(Feature).to receive(:enabled?).with(:onboarding).and_return(true)
        sign_in create(:user, :new_user)

        get path

        expect(response).to have_http_status(:ok)
        expect(response).not_to redirect_to(onboarding_path)
        expect(response.body).to include("Sign out")
      end
    end
  end
end
