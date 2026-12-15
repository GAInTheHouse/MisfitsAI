# frozen_string_literal: true

require "rails_helper"

RSpec.describe ApplicationHelper, type: :helper do
  describe "#document_title" do
    it "is the wordmark when the page sets no title" do
      expect(helper.document_title).to eq("misfitAI")
    end

    it "joins the page name and the wordmark once" do
      helper.content_for(:title, "Wardrobe")

      expect(helper.document_title).to eq("Wardrobe · misfitAI")
    end
  end
end
