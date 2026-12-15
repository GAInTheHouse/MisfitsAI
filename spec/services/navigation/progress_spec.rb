# frozen_string_literal: true

require "rails_helper"

RSpec.describe Navigation do
  describe ".build" do
    def attach_setup_data(user)
      create(:garment, user: user, category: "top")
      create(:garment, user: user, category: "bottom")
      create(:garment, user: user, category: "dress")
      user.update!(google_calendar_connected_at: Time.current)
      plan = create(:week_plan, user: user, week_start: Planner::Week.current_start(user), source: "demo")
      create(:week_event, week_plan: plan, event_type: "work_meeting")
      create(:outfit_recommendation, week_plan: plan)
    end

    context "when onboarding_step is 0" do
      let(:user) { create(:user, onboarding_step: 0) }

      it "is false for every flag even with garments, a demo week, and a Google connection" do
        attach_setup_data(user)

        expect(described_class.build(user)).to have_attributes(
          profile_complete: false,
          wardrobe_complete: false,
          calendar_complete: false,
          outfits_complete: false
        )
      end
    end

    context "when onboarding_step is 2" do
      let(:user) { create(:user, onboarding_step: 2) }

      it "marks only the profile complete, even with that same setup data" do
        attach_setup_data(user)

        expect(described_class.build(user)).to have_attributes(
          profile_complete: true,
          wardrobe_complete: false,
          calendar_complete: false,
          outfits_complete: false
        )
      end
    end

    context "when onboarding_step is 3" do
      let(:user) { create(:user, onboarding_step: 3) }

      it "keeps the wardrobe open while the profile stays complete" do
        attach_setup_data(user)

        expect(described_class.build(user)).to have_attributes(
          profile_complete: true,
          wardrobe_complete: false,
          calendar_complete: false,
          outfits_complete: false
        )
      end
    end

    context "when onboarding_step is 4" do
      let(:user) { create(:user, onboarding_step: 4) }

      it "checks profile and wardrobe and leaves calendar and outfits open" do
        attach_setup_data(user)

        expect(described_class.build(user)).to have_attributes(
          profile_complete: true,
          wardrobe_complete: true,
          calendar_complete: false,
          outfits_complete: false
        )
      end
    end

    context "when onboarding_step is 5 and onboarding is not finished" do
      let(:user) { create(:user, :onboarded_step_5) }

      it "checks profile and wardrobe and leaves calendar and outfits open" do
        attach_setup_data(user)

        expect(described_class.build(user)).to have_attributes(
          profile_complete: true,
          wardrobe_complete: true,
          calendar_complete: false,
          outfits_complete: false
        )
      end
    end

    context "when onboarding is complete" do
      let(:user) { create(:user, :onboarded) }

      it "marks every flag complete with no garments and no week plan" do
        expect(user.garments).to be_empty
        expect(user.week_plans).to be_empty

        expect(described_class.build(user)).to have_attributes(
          profile_complete: true,
          wardrobe_complete: true,
          calendar_complete: true,
          outfits_complete: true
        )
      end
    end
  end
end
