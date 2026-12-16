# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Page names and titles", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  def title_text
    Nokogiri::HTML(response.body).at_css("title").text
  end

  it "names the week plan Calendar in the heading, the tab, and the nav" do
    get week_plan_path

    html = Nokogiri::HTML(response.body)
    expect(html.at_css("h1").text).to eq("Calendar")
    expect(html.css("h1").map { _1.text }).not_to include("Week Plan")
    expect(title_text).to eq("Calendar · misfitAI")
    expect(html.at_css("header nav").text).to include("Calendar")
    expect(response.body).to include("Connect Google Calendar")
    expect(response.body).not_to include("misfitAI · misfitAI")
  end

  it "gives Wardrobe, Outfits, and Profile distinct titles" do
    get wardrobe_path
    expect(title_text).to eq("Wardrobe · misfitAI")

    get outfits_path
    expect(title_text).to eq("Your Outfits · misfitAI")

    get profile_path
    expect(title_text).to eq("Profile · misfitAI")
    expect(response.body).not_to include("misfitAI · misfitAI")
  end

  it "titles search and its results" do
    get new_wardrobe_search_path
    expect(title_text).to eq("Search · misfitAI")

    allow(Wardrobe::Search::ImageSearch).to receive(:call).and_return([])
    post wardrobe_searches_path, params: { search: { keywords: "oxford shirt" } }
    expect(title_text).to eq("Search results · misfitAI")
  end

  it "shows Men for a male profile and keeps the stored gender keys" do
    user.profile.update!(gender: "male")

    get profile_path

    text = Nokogiri::HTML(response.body).text
    expect(text).to include("Men")
    expect(text).not_to match(/\bMale\b/)

    radios = Nokogiri::HTML(response.body).css("#profile_personal input[name='user_profile[gender]']")
    expect(radios.map { _1["value"] }).to eq(%w[female male other])
    expect(radios.map { _1.parent.text.squish }).to eq(%w[Women Men Other])
  end

  it "uses the same gender labels on onboarding" do
    new_user = create(:user, :new_user)
    sign_in new_user

    get onboarding_path

    labels = Nokogiri::HTML(response.body).css("input[name='user_profile[gender]']").map { _1.parent.text.squish }
    values = Nokogiri::HTML(response.body).css("input[name='user_profile[gender]']").map { _1["value"] }
    expect(labels).to eq(%w[Women Men Other])
    expect(values).to eq(%w[female male other])
    expect(title_text).to eq("Welcome · misfitAI")
    expect(response.body).not_to include("Non-binary", "Women's", "Men's")
  end

  it "keeps Any, Men, and Women on search" do
    get new_wardrobe_search_path

    pills = Nokogiri::HTML(response.body).css("input[name='search[gender]']").map { [ _1["value"], _1.parent.text.squish ] }
    expect(pills).to eq([ [ "", "Any" ], [ "men", "Men" ], [ "women", "Women" ] ])
    expect(response.body).not_to include("Unisex")
  end

  it "titles the signed-out home page and the sign-in card" do
    sign_out user

    get root_path
    expect(title_text).to eq("Welcome · misfitAI")

    get new_user_session_path
    expect(title_text).to eq("Sign in · misfitAI")
    expect(response.body).to include("Plan the week in clothes you already own.")
    expect(response.body).to include("See the full introduction")
    expect(response.body).not_to include("misfitAI · misfitAI")
  end

  it "titles a full-page receipt and photo intake from the section name" do
    get new_wardrobe_receipt_path
    expect(title_text).to eq("Receipt · misfitAI")

    get new_wardrobe_photo_intake_path
    expect(title_text).to eq("Photo AI · misfitAI")
  end

  it "uses the in-app not-found page when a record is missing" do
    get edit_garment_path("missing")

    expect(response).to have_http_status(:not_found)
    expect(response.body).to include("This page is not here.")
    expect(response.body).to include("<title>misfitAI</title>")
    expect(response.body).not_to include("misfitAI · misfitAI")
    expect(response.body).to include("Sign out")
    expect(response.body).to include("Wardrobe")
  end
end
