# frozen_string_literal: true

module Shopping
  class GapAnalyzer
    MAX_RECOMMENDATIONS = 5

    def self.call(user:)
      new(user:).call
    end

    def initialize(user:)
      @user = user
      @garments = user.garments.visible.to_a
      @profile = user.try(:profile) || user.try(:user_profile)
      @event_counts = upcoming_event_counts
      @engagement = engagement_signals
    end

    def call
      Shopping::Catalog.all
        .reject { |item| satisfied?(item) }
        .map { |item| score_gap(item) }
        .sort_by { |scored| -scored[:impact_score] }
        .first(MAX_RECOMMENDATIONS)
    end

    private

    def satisfied?(item)
      @garments.any? { |garment| item[:matcher].call(garment) }
    end

    def score_gap(item)
      score = item[:base_impact]
      reasons = []
      signals = { "wardrobe_count" => @garments.size }

      if @event_counts["work_meeting"].to_i >= 2 && item[:occasions].include?("work_meeting")
        score += 12
        reasons << "You have #{@event_counts['work_meeting']} work meetings on your calendar"
        signals["work_meetings"] = @event_counts["work_meeting"]
      end

      if @event_counts["date_night"].to_i >= 1 && item[:occasions].include?("date_night")
        score += 6
        reasons << "Elevates your upcoming date night looks"
        signals["date_nights"] = @event_counts["date_night"]
      end

      category_count = @garments.count { |g| g.category == item[:category] }
      if category_count.zero?
        score += 10
        reasons << "You currently have no #{item[:category]} pieces in your wardrobe"
      else
        reasons << "Pairs across your #{pairable_count(item)} existing pieces to unlock new outfits"
      end

      if avoided_colors.include?(item[:color_primary])
        score -= 15
      elsif favorite_colors.include?(item[:color_primary])
        score += 5
        reasons << "Matches your preferred #{item[:color_primary]} color palette"
      end

      clicks = @engagement.dig(:clicks_by_category, item[:category]).to_i
      dismisses = @engagement.dig(:dismisses_by_category, item[:category]).to_i
      score += [ clicks * 3, 9 ].min
      score -= [ dismisses * 5, 15 ].min

      {
        item: item,
        impact_score: score.clamp(1, 100),
        rationale: reasons.uniq.join(". ") + ".",
        context_signals: signals,
        options: filter_and_rank_options(item[:options])
      }
    end

    def pairable_count(item)
      other_categories = Garment::CATEGORIES - [ item[:category] ]
      [ @garments.count { |g| other_categories.include?(g.category) }, 1 ].max
    end

    def filter_and_rank_options(options)
      target_gender = mapped_gender
      fav_brands = favorite_brands
      fav_colors = favorite_colors

      filtered = options.select do |opt|
        target_gender.nil? || opt["gender"] == "unisex" || opt["gender"] == target_gender
      end
      filtered = options if filtered.empty?

      filtered.sort_by do |opt|
        brand_match = fav_brands.include?(opt["brand"].to_s.downcase) ? 0 : 1
        color_match = fav_colors.include?(opt["color"].to_s.downcase) ? 0 : 1
        [ brand_match, color_match, opt["price_cents"].to_i ]
      end.first(4)
    end

    def mapped_gender
      case @profile&.gender
      when "female" then "women"
      when "male" then "men"
      else nil
      end
    end

    def favorite_colors
      Array(@profile&.try(:favorite_colors)).map { |c| c.to_s.downcase }
    end

    def avoided_colors
      Array(@profile&.try(:avoided_colors)).map { |c| c.to_s.downcase }
    end

    def favorite_brands
      Array(@profile&.try(:favorite_brands)).map { |b| b.to_s.downcase }
    end

    def upcoming_event_counts
      return {} unless @user.respond_to?(:week_plans)

      WeekEvent.joins(:week_plan)
               .where(week_plans: { user_id: @user.id })
               .where(date: 7.days.ago.to_date..14.days.from_now.to_date)
               .group(:event_type)
               .count
    rescue StandardError
      {}
    end

    def engagement_signals
      events = @user.purchase_recommendation_events.joins(:purchase_recommendation)
      {
        clicks_by_category: events.where(event_type: "click").group("purchase_recommendations.category").count,
        dismisses_by_category: events.where(event_type: "dismiss").group("purchase_recommendations.category").count
      }
    end
  end
end
