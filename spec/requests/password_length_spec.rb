# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Password length", type: :request do
  TOO_SHORT = "Password is too short (minimum is 8 characters)"
  TOO_LONG = "Password is too long (maximum is 72 characters)"

  def sign_up(password, email:)
    post user_registration_path, params: {
      user: {
        email: email,
        password: password,
        password_confirmation: password
      }
    }
  end

  it "shows an 8-character minimum on sign up" do
    get new_user_registration_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("8 characters minimum")
    expect(response.body).not_to include("6 characters minimum")
  end

  it "rejects a 5-character password once" do
    sign_up("short", email: "short@example.com")

    expect(response.body.scan(TOO_SHORT).size).to eq(1)
    expect(response.body).not_to include("minimum is 6")
  end

  it "rejects a 7-character password once" do
    sign_up("sevench", email: "seven@example.com")

    expect(response.body.scan(TOO_SHORT).size).to eq(1)
    expect(response.body).not_to include("minimum is 6")
  end

  it "creates a user with an 8-character password" do
    expect { sign_up("eightchr", email: "eight@example.com") }.to change(User, :count).by(1)
  end

  it "rejects a 73-character password once" do
    sign_up("a" * 73, email: "long@example.com")

    expect(response.body.scan(TOO_LONG).size).to eq(1)
  end

  it "creates a user with a 72-character password" do
    expect { sign_up("a" * 72, email: "max@example.com") }.to change(User, :count).by(1)
  end

  it "shows an 8-character minimum on account settings" do
    sign_in create(:user)

    get edit_user_registration_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("8 characters minimum")
    expect(response.body).not_to include("6 characters minimum")
  end

  it "rejects a new 5-character password once" do
    sign_in create(:user)

    put user_registration_path, params: {
      user: {
        password: "short",
        password_confirmation: "short",
        current_password: "password123"
      }
    }

    expect(response.body.scan(TOO_SHORT).size).to eq(1)
    expect(response.body).not_to include("minimum is 6")
  end

  it "stays valid when an existing user changes time zone without assigning a password" do
    user = create(:user).reload
    user.time_zone = "Asia/Tokyo"

    expect(user).to be_valid
    expect(user.save).to be(true)
  end
end
