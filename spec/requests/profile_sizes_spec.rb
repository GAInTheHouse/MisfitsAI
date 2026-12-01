# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Profile sizes (issue #56)", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  def patch_sizes(**attrs)
    patch profile_path, params: { section: "sizes", user_profile: attrs }, as: :turbo_stream
  end

  it "saves a shoe size with its sizing system" do
    patch_sizes(shoe_size: "10", shoe_size_system: "US")
    expect(user.profile.reload).to have_attributes(shoe_size: "10", shoe_size_system: "US")
    expect(response.body).to include("Saved: 10 (US)")
  end

  it "keeps the form values and shows the error when the system is missing" do
    patch_sizes(shoe_size: "42", shoe_size_system: "")
    expect(user.profile.reload.shoe_size).to be_nil
    html = Nokogiri::HTML(response.body.gsub(%r{</?template>}, ""))
    expect(html.at_css("#shoe_size")["value"]).to eq("42")
    expect(html.text).to include("Choose the sizing system for your shoe size")
  end

  it "updates the section inside its frame, so the frame survives for the next save" do
    patch_sizes(shoe_size: "10", shoe_size_system: "US")
    expect(response.body).to include('<turbo-stream action="update" target="profile_sizes">')
    expect(response.body).not_to include('action="replace" target="profile_sizes"')
  end

  it "lists every sizing system and asks about a size saved without one" do
    user.profile.update_columns(shoe_size: "9", shoe_size_system: nil)
    get profile_path
    html = Nokogiri::HTML(response.body)
    expect(html.css("#shoe_size_system option").map { _1["value"] }).to eq([ "", *UserProfile::SHOE_SIZE_SYSTEMS ])
    expect(html.text).to include("Which sizing system is 9 in?")
  end
end
