# frozen_string_literal: true

module Shopping
  class TrackEvent
    def self.call(user:, recommendation:, event_type:, option_index: nil, metadata: {})
      PurchaseRecommendationEvent.create!(
        user: user,
        purchase_recommendation: recommendation,
        event_type: event_type.to_s,
        option_index: option_index,
        metadata: metadata || {}
      )
    end
  end
end
