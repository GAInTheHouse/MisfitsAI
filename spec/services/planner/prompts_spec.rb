# frozen_string_literal: true

require "rails_helper"

RSpec.describe Planner::Prompts do
  describe ".explanation_prompt" do
    let(:user) { create(:user) }
    let(:plan) { create(:week_plan, user:) }

    it "tells the model a date night with only casual shorts is the best available option" do
      top = create(:garment, :top, user:, formality: "casual", name: "Striped T Shirt")
      shorts = create(:garment, :bottom, user:, formality: "casual", name: "Pink Shorts")
      rec = create(:outfit_recommendation, week_plan: plan, event_type: "date_night", top:, bottom: shorts)

      prompt = described_class.explanation_prompt(rec)

      expect(prompt).to include("Event: Date night")
      expect(prompt).to include("This outfit is the best available casual option.")
      expect(prompt).to include("Do not call it perfect or ideal for the occasion.")
    end

    it "does not add the fallback when the outfit used a smart-casual piece" do
      top = create(:garment, :top, user:, formality: "smart_casual", name: "Silk Shirt")
      shorts = create(:garment, :bottom, user:, formality: "casual", name: "Pink Shorts")
      rec = create(:outfit_recommendation, week_plan: plan, event_type: "date_night", top:, bottom: shorts)

      expect(described_class.explanation_prompt(rec)).not_to include("best available casual option")
    end

    it "does not add the fallback when a dressier piece existed but was not chosen" do
      chosen = create(:garment, :top, user:, formality: "casual", name: "Striped T Shirt")
      create(:garment, :top, user:, formality: "smart_casual", name: "Silk Shirt")
      shorts = create(:garment, :bottom, user:, formality: "casual", name: "Pink Shorts")
      rec = create(:outfit_recommendation, week_plan: plan, event_type: "date_night", top: chosen, bottom: shorts)

      expect(described_class.explanation_prompt(rec)).not_to include("best available casual option")
    end

    it "ignores a preferred-tier piece the planner cannot wear" do
      user.profile.update!(gender: "male")
      top = create(:garment, :top, user:, formality: "casual", gender: "men", name: "Striped T Shirt")
      shorts = create(:garment, :bottom, user:, formality: "casual", gender: "men", name: "Pink Shorts")
      create(:garment, user:, category: "dress", formality: "smart_casual", gender: "women", name: "Slip Dress")
      rec = create(:outfit_recommendation, week_plan: plan, event_type: "date_night", top:, bottom: shorts)

      expect(described_class.explanation_prompt(rec)).to include("best available casual option")
    end
  end
end
