# frozen_string_literal: true

module Shopping
  class MarkPurchased
    def self.call(user:, recommendation:, option_index: nil)
      new(user:, recommendation:, option_index:).call
    end

    def initialize(user:, recommendation:, option_index: nil)
      @user = user
      @recommendation = recommendation
      @option_index = option_index
    end

    def call
      return @recommendation.purchased_garment if @recommendation.purchased? && @recommendation.purchased_garment.present?

      option = @option_index.present? ? @recommendation.option_at(@option_index) : @recommendation.options.first

      garment_attrs = {
        name: option&.dig("name").presence || @recommendation.title,
        category: @recommendation.category,
        sub_category: @recommendation.sub_category,
        color_primary: option&.dig("color").presence || @recommendation.color_primary,
        formality: @recommendation.formality,
        seasonality: @recommendation.seasonality,
        brand: option&.dig("brand"),
        price_cents: option&.dig("price_cents"),
        source_url: option&.dig("url")
      }

      garment = nil
      PurchaseRecommendation.transaction do
        garment = Wardrobe::AddGarments.call(
          user: @user,
          items: [ garment_attrs ],
          source: :recommendation,
          generate_images: true
        ).first

        @recommendation.update!(
          status: "purchased",
          purchased_garment: garment,
          purchased_at: Time.current
        )

        Shopping::TrackEvent.call(
          user: @user,
          recommendation: @recommendation,
          event_type: "add_to_wardrobe",
          option_index: @option_index.present? ? @option_index.to_i : nil,
          metadata: { garment_id: garment.id, brand: garment.brand }
        )
      end

      garment
    end
  end
end
