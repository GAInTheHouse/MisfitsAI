# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Account settings (issue #115)", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  it "links Account from Profile" do
    get profile_path
    html = Nokogiri::HTML(response.body)
    link = html.css("a").find { _1.text.strip == "Account" }

    expect(link["href"]).to eq(edit_user_registration_path)
  end

  it "renders visible account controls" do
    get edit_user_registration_path
    html = Nokogiri::HTML(response.body)

    expect(html.at_css("h1").text.strip).to eq("Account")
    expect(html.at_css("input.input[name='user[email]']")["value"]).to eq(user.email)

    %w[password password_confirmation current_password].each do |field|
      expect(html.at_css("input.input[name='user[#{field}]']")).to be_present
    end

    expect(html.at_css("input[name='user[password]']")["required"]).to be_nil
    expect(html.at_css("input[name='user[password_confirmation]']")["required"]).to be_nil
    expect(html.at_css("input[name='user[current_password]']")["required"]).to eq("required")

    submit = html.at_css("button.btn-primary")
    expect(submit["value"]).to eq("Update")
    expect(submit.text.strip).to eq("Update")

    back = html.css("a").find { _1.text.strip == "Back to profile" }
    expect(back["href"]).to eq(profile_path)

    expect(response.body).not_to include("javascript:history.back")
    expect(response.body).not_to include("Unhappy?")

    cancels = html.css("button, input[type=submit]").select { |el|
      el.text.strip == "Cancel my account" || el["value"] == "Cancel my account"
    }
    expect(cancels.size).to eq(1)
    expect(cancels.first["class"]).to include("btn-ghost")
    expect(cancels.first.ancestors("form").first["data-turbo-confirm"]).to eq(
      "Cancel your account? This cannot be undone."
    )

    profile_links = html.css("a").select { _1.text.strip == "Profile" }
    expect(profile_links).not_to be_empty
    expect(profile_links).to all(satisfy { _1["class"].to_s.include?("font-semibold") })
  end

  it "updates the email when the current password is correct" do
    put user_registration_path, params: {
      user: {
        email: "renamed@example.com",
        password: "",
        password_confirmation: "",
        current_password: "password123"
      }
    }

    expect(user.reload.email).to eq("renamed@example.com")
    expect(response).to be_redirect
  end

  it "rejects a save without the current password" do
    original_email = user.email

    put user_registration_path, params: {
      user: { email: "other@example.com" }
    }

    expect(user.reload.email).to eq(original_email)
    html = Nokogiri::HTML(response.body)
    alert = html.at_css("[role=alert]")
    expect(alert).to be_present
    expect(alert.text).to include("Current password")
  end

  it "deletes the account and leaves the edit page" do
    account = create(:user, :onboarded)
    sign_in account

    expect { delete user_registration_path }.to change(User, :count).by(-1)
    expect(User.exists?(account.id)).to be(false)
    expect(response).to be_redirect
    expect(response.headers["Location"]).not_to include(edit_user_registration_path)
  end
end
