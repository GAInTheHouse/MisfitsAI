# frozen_string_literal: true

module Shopping
  class RecommendationBuilder
    def self.call(user:)
      new(user:).call
    end

    def initialize(user:)
      @user = user
    end

    def call
      scored_gaps = Shopping::GapAnalyzer.call(user: @user)
      existing_by_key = @user.purchase_recommendations.index_by(&:gap_key)
      active_keys = []

      PurchaseRecommendation.transaction do
        scored_gaps.each do |entry|
          item = entry[:item]
          existing = existing_by_key[item[:gap_key]]
          next if existing&.purchased? || existing&.dismissed?

          refresh_count = existing&.context_signals&.dig("refresh_count").to_i + 1
          rotated_options = Array(entry[:options]).dup
          rotated_options.rotate!(refresh_count % rotated_options.length) if rotated_options.length > 1

          merged_signals = (entry[:context_signals] || {}).merge(
            "refreshed_at" => Time.current.iso8601,
            "refresh_count" => refresh_count
          )

          rec = existing || @user.purchase_recommendations.build(gap_key: item[:gap_key])
          rec.assign_attributes(
            title: item[:title],
            category: item[:category],
            sub_category: item[:sub_category],
            color_primary: item[:color_primary],
            formality: item[:formality],
            seasonality: item[:seasonality],
            rationale: entry[:rationale],
            impact_score: entry[:impact_score],
            options: rotated_options,
            context_signals: merged_signals,
            status: "active"
          )
          rec.save!
          active_keys << item[:gap_key]
        end

        @user.purchase_recommendations.where(status: "active").where.not(gap_key: active_keys).delete_all
      end

      @user.purchase_recommendations.active.to_a
    end
  end
end
