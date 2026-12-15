# frozen_string_literal: true

require "rails_helper"

RSpec.describe UserProfile do
  describe "gender on onboarding (issue #163)" do
    it "allows a blank gender on save and rejects it for onboarding" do
      profile = build(:user_profile, gender: nil)

      expect(profile).to be_valid
      expect(profile).not_to be_valid(:onboarding)
      expect(profile.errors[:gender]).to eq([ "Choose Women's, Men's, or Non-binary" ])
    end

    it "accepts Women's, Men's, and Non-binary for onboarding" do
      %w[female male other].each do |gender|
        expect(build(:user_profile, gender: gender)).to be_valid(:onboarding)
      end
    end

    it "still creates a profile with no gender on signup" do
      expect(build(:user_profile)).to be_valid

      user = create(:user)
      expect(user.profile).to be_persisted
      expect(user.profile.gender).to be_nil
    end
  end

  it "rejects overlapping favorite and avoided colors" do
    profile = build(:user_profile, favorite_colors: %w[blue], avoided_colors: %w[blue])
    expect(profile).not_to be_valid
    expect(profile.errors[:base]).to include("A color can't be both favorite and avoided")
  end

  describe "shoe size system (issue #56)" do
    let(:user) { create(:user) }
    let(:profile) { user.profile }

    it "saves a size together with its system and labels it" do
      expect(profile.update(shoe_size: " 10 ", shoe_size_system: "US")).to be(true)
      expect(profile.reload).to have_attributes(shoe_size: "10", shoe_size_system: "US", shoe_size_label: "10 (US)")
    end

    it "requires a system when a size is entered" do
      expect(profile.update(shoe_size: "42", shoe_size_system: "")).to be(false)
      expect(profile.errors[:shoe_size_system].first).to start_with("Choose the sizing system")
    end

    it "rejects a system outside the list" do
      expect(profile.update(shoe_size: "42", shoe_size_system: "Mars")).to be(false)
      expect(profile.errors[:shoe_size_system]).to include("is not included in the list")
    end

    it "clears the system when the size is removed" do
      profile.update!(shoe_size: "9", shoe_size_system: "UK")
      profile.update!(shoe_size: "")
      expect(profile.reload).to have_attributes(shoe_size: nil, shoe_size_system: nil, shoe_size_label: nil)
    end

    context "with a size saved before #56, without a system" do
      before { profile.update_columns(shoe_size: "9", shoe_size_system: nil) }

      it "still saves the other size fields and asks for the system" do
        expect(profile.reload.update(top_size: "M")).to be(true)
        expect(profile).to be_shoe_size_system_missing
        expect(profile.shoe_size_label).to eq("9")
      end

      it "requires the system once the size itself changes" do
        expect(profile.reload.update(shoe_size: "10")).to be(false)
        expect(profile.reload.update(shoe_size: "10", shoe_size_system: "EU")).to be(true)
      end
    end
  end
end
