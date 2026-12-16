# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Profile style choices (issue #159)", type: :request do
  let(:user) { create(:user, :onboarded) }

  before { sign_in user }

  def patch_style(**attrs)
    patch profile_path, params: { section: "style", user_profile: attrs }, as: :turbo_stream
  end

  it "shows the aesthetics, palette, and brands saved during onboarding" do
    user.profile.update!(
      aesthetics: %w[casual minimalist],
      style_color_tones: %w[neutrals],
      brands: [ "Levi's", "Uniqlo" ],
      skin_tone: "light",
      favorite_colors: %w[navy]
    )

    get profile_path
    html = Nokogiri::HTML(response.body)

    expect(html.text).to include("Casual", "Minimalist", "Neutrals")
    checked = html.css("input[name='user_profile[brands][]']").select { |input| input.key?("checked") }.map { |input| input["value"] }
    expect(checked).to include("Levi's", "Uniqlo")
    expect(html.at_css("input[name='user_profile[skin_tone]']")).to be_present
    expect(html.at_css("input[name='user_profile[favorite_colors][]']")).to be_present
  end

  it "saves the style choices with the rest of the style section" do
    patch_style(
      skin_tone: "medium",
      aesthetics: %w[casual minimalist],
      style_color_tones: %w[neutrals],
      brands: [ "Levi's", "Uniqlo" ]
    )

    expect(user.profile.reload).to have_attributes(
      skin_tone: "medium",
      aesthetics: %w[casual minimalist],
      style_color_tones: %w[neutrals],
      brands: [ "Levi's", "Uniqlo" ]
    )
    expect(response.body).to include('<turbo-stream action="update" target="profile_style">')
    expect(response.body).not_to include('action="replace" target="profile_style"')
    expect(response.body).to include("Saved")
  end

  it "clears aesthetics, palette, and brands when those arrays are omitted" do
    user.profile.update!(
      skin_tone: "medium",
      aesthetics: %w[casual],
      style_color_tones: %w[neutrals],
      brands: [ "Uniqlo" ]
    )

    patch_style(skin_tone: "medium")

    expect(user.profile.reload).to have_attributes(
      skin_tone: "medium",
      aesthetics: [],
      style_color_tones: [],
      brands: []
    )
  end

  it "does not write style choices when a color is both favorite and avoided" do
    user.profile.update!(
      aesthetics: %w[casual],
      style_color_tones: %w[neutrals],
      brands: [ "Uniqlo" ]
    )

    patch_style(
      favorite_colors: %w[blue],
      avoided_colors: %w[blue],
      aesthetics: %w[minimalist],
      style_color_tones: %w[bold],
      brands: [ "Zara" ]
    )

    html = Nokogiri::HTML(response.body.gsub(%r{</?template>}, ""))
    expect(html.text).to include("A color can't be both favorite and avoided")
    expect(user.profile.reload).to have_attributes(
      aesthetics: %w[casual],
      style_color_tones: %w[neutrals],
      brands: [ "Uniqlo" ]
    )
  end
end
