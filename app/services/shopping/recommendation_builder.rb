# frozen_string_literal: true

module Shopping
  class RecommendationBuilder
    # A headline word counts only when a saved option still has that shape.
    SHAPE_MENTIONS = {
      "hoops" => /hoops/i,
      "belt" => /\bbelts?\b/i,
      "watch" => /\bwatches\b|\bwatch\b/i,
      "blazer" => /\bblazers?\b/i,
      "sneaker" => /\bsneakers?\b/i,
      "loafer" => /\bloafers?\b/i,
      "coat" => /\bcoats?\b|\btrench\b/i,
      "trouser" => /\btrousers?\b/i,
      "sweater" => /\bsweaters?\b|\bcrewneck\b/i
    }.freeze

    SHAPE_TITLES = {
      "hoops" => "Minimalist Gold Hoops",
      "belt" => "Classic Leather Belt",
      "watch" => "Minimalist Leather Watch",
      "blazer" => "Structured Black Blazer",
      "sneaker" => "Clean White Leather Sneakers",
      "loafer" => "Polished Dress Loafers",
      "coat" => "Neutral Wool Coat",
      "trouser" => "Tailored Neutral Trousers",
      "sweater" => "Fine-Knit Merino Crewneck"
    }.freeze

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
          enriched_options = enrich_options_with_images(rotated_options, existing)

          merged_signals = (entry[:context_signals] || {}).merge(
            "refreshed_at" => Time.current.iso8601,
            "refresh_count" => refresh_count
          )

          rec = existing || @user.purchase_recommendations.build(gap_key: item[:gap_key])
          rec.assign_attributes(
            title: title_for(item, enriched_options),
            category: item[:category],
            sub_category: item[:sub_category],
            color_primary: item[:color_primary],
            formality: item[:formality],
            seasonality: item[:seasonality],
            rationale: entry[:rationale],
            impact_score: entry[:impact_score],
            options: enriched_options,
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

    private

    def title_for(item, options)
      title = item[:title].to_s
      shapes = option_shapes(options)
      return title if shapes.empty? || title_matches_shapes?(title, shapes)

      shapes.filter_map { |shape| SHAPE_TITLES[shape] }.join(" or ").presence || title
    end

    def title_matches_shapes?(title, shapes)
      SHAPE_MENTIONS.none? { |shape, pattern| title.match?(pattern) && !shapes.include?(shape) }
    end

    def option_shapes(options)
      Array(options).filter_map { |opt| (opt["shape"] || opt[:shape]).presence }.uniq
    end

    def enrich_options_with_images(options, existing)
      existing_by_name = Array(existing&.options).each_with_object({}) do |opt, acc|
        key = opt["name"] || opt[:name]
        acc[key] = opt if key.present?
      end

      options.map do |opt|
        opt_hash = opt.stringify_keys
        fetched_url = Shopping::ProductImageFetcher.fetch(
          brand: opt_hash["brand"],
          name: opt_hash["name"],
          color: opt_hash["color"]
        )
        fallback_url = existing_by_name[opt_hash["name"]]&.dig("image_url") || opt_hash["image_url"]
        opt_hash.merge("image_url" => fetched_url.presence || fallback_url)
      end
    end
  end
end
