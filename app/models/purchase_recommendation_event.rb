# frozen_string_literal: true

class PurchaseRecommendationEvent < ApplicationRecord
  EVENT_TYPES = %w[view click add_to_wardrobe dismiss].freeze

  belongs_to :user
  belongs_to :purchase_recommendation

  validates :event_type, presence: true, inclusion: { in: EVENT_TYPES }
end
