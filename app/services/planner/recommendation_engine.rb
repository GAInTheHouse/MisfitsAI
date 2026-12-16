# frozen_string_literal: true

module Planner
  # Pure rules-based outfit selection (design doc 6.8).
  class RecommendationEngine
    TOP_SUBCATEGORIES = %w[shirt blouse sweater t-shirt t_shirt tank_top blazer vest jacket halter_neck
      activewear_top crop_top cardigan bodysuit hoodie polo turtleneck henley flannel sweatshirt].to_set
    BOTTOM_SUBCATEGORIES = %w[pants jeans trousers skirt shorts leggings activewear_bottom culottes chinos
      sweatpants cargo_pants dress_pants wide_leg_pants].to_set

    FORMALITY_CHAINS = {
      "work_meeting" => [ %w[formal business], %w[smart_casual] ],
      "date_night"   => [ %w[smart_casual], %w[casual], %w[formal business] ],
      "gym"          => [ %w[casual], %w[smart_casual] ],
      "casual"       => [ %w[casual], %w[smart_casual] ]
    }.freeze
    FALLBACK_CHAIN = [ %w[casual], %w[smart_casual] ].freeze

    EXCLUDED_SUBCATEGORIES = {
      "work_meeting" => %w[tank_top crop_top graphic_tee halter_neck bodysuit hoodie].to_set,
      "gym"          => %w[blazer vest oxford heels pumps loafers dress_pants].to_set
    }.freeze

    GYM_TAILORING_SUBSTRINGS = [ "blazer", "tux", "tailored jacket", "tailored trouser", "dress pant",
      "dress shirt", "oxford shirt", "pencil skirt", "stiletto", "pump" ].freeze
    GYM_DRESS_SHOE_RE = /\b(heels?|pumps?|stilettos?|oxfords?|loafers?)\b/i
    SUIT_WORD_RE      = /\bsuit\b/i

    SIZE_BANDS = [ %w[xxs 00 0], %w[xs 2 4 6], %w[s small 8 10], %w[m medium 12 14], %w[l large 16 18],
      %w[xl x-large 20 22], %w[xxl 2xl 24 26], %w[xxxl 3xl 28 30] ].map(&:to_set).freeze

    WARM_COLORS = %w[red orange yellow gold amber coral rust terracotta brown beige tan camel sand cream
      ivory olive mustard peach salmon].to_set
    COOL_COLORS = %w[blue navy indigo violet purple lilac lavender teal cyan turquoise mint green sage
      emerald grey gray silver white black].to_set
    COLOR_MATCH_BONUS   = 0.5
    COLOR_AVOID_PENALTY = -2.0
    COLOR_TONE_BONUS    = 0.2

    STRUCTURED_TOP_RE = /\b(blazer|sport coat|suit jacket|suit coat|double-breasted|peacoat)\b/i
    BLAZER_RE         = /\bblazer\b/i
    DRESS_SHOE_RE     = /\b(heel|pump|stiletto|oxford|loafer|wingtip|brogue)s?\b/i
    OUTERWEAR_EVENTS  = %w[work_meeting casual].to_set
    # Shared with LimitedWardrobeNote. Hotter than this clears a jacket.
    # A cold forecast does not add outerwear pick_outerwear would skip.
    HOT_OUTERWEAR_ABOVE_F = 80
    SLEEPWEAR_RE      = /\b(pj|pjs|pajama|pyjama|pajamas|pyjamas|sleepwear|nightwear|loungewear)\b/i
    SLEEPWEAR_EVENTS  = %w[work_meeting date_night].to_set

    # events: anything with #date and #event_type, in order: WeekEvents (one outfit per day) or
    # Planner::Segments (issue #8, one outfit per time block; a segment's #chain overrides the formality chain).
    # recently_worn_ids: garment ids the user confirmed wearing lately; they lose ties to unworn pieces.
    def self.call(garments:, events:, context:, recently_worn_ids: Set.new, forecasts: {})
      new(garments:, events:, context:, recently_worn_ids:, forecasts:).call
    end

    # Drops the opposite department. Male wardrobes skip women's pieces, and the reverse.
    # Nil and other genders keep every piece. LimitedWardrobeNote uses the same filter.
    def self.wearable(garments, gender)
      opposite = case gender.to_s.downcase
      when "male" then "women"
      when "female" then "men"
      end
      return garments unless opposite

      garments.reject { |garment| garment.gender == opposite }
    end

    def initialize(garments:, events:, context:, recently_worn_ids: Set.new, forecasts: {})
      @garments = garments
      @events = events
      @context = context
      @recently_worn = recently_worn_ids.to_set
      @avoid_words = color_word_set(@context.avoided_colors)
      @fav_words = color_word_set(@context.favorite_colors)
      @tone = @context.color_tone&.to_s&.downcase
      @forecasts = forecasts
      @week_counts = Hash.new(0)
    end

    def call
      pool  = apply_gender_filter(@garments).reject(&:hidden_from_recommendations)
      label = size_label(@context.measurements)
      used  = Set.new

      @events.each_with_index.map do |event, day_index|
        weather = @forecasts[event.date]
        displayed = event.event_type
        type      = displayed == "none" ? "casual" : displayed
        chain     = (event.chain if event.respond_to?(:chain)) || FORMALITY_CHAINS.fetch(type, FALLBACK_CHAIN)
        gym       = type == "gym" ? method(:gym_allowed?) : nil
        tiebreak  = type == "work_meeting" ? ->(g) { structured_jacket?(g) ? 1 : 0 } : nil

        top = bottom = dress = nil
        if type == "date_night"
          dress = pick(pool, method(:dress?), chain, used:, event_type: type, label:, allow_reuse: false)
        end

        unless dress
          top    = pick(pool, method(:top?), chain, used:, event_type: type, label:, extra: gym, tiebreak:)
          bottom = pick(pool, method(:bottom?), chain, used:, event_type: type, label:, extra: gym)
          if top.nil? || bottom.nil?
            fallback = pick(pool, method(:dress?), chain, used:, event_type: type, label:, extra: gym)
            if fallback
              dress = fallback
              top = bottom = nil
            end
          end
        end

        [ top, bottom, dress ].compact.each { used << _1.id; @week_counts[_1.id] += 1 }

        outerwear = pick_outerwear(pool, top:, displayed:, day_index:)
        if weather
          temp = (weather[:temp_f] || weather[:temp]).to_i
          # Hot days drop a layer. A cold forecast must not attach outerwear pick_outerwear
          # would skip, so gym stays jacket-free.
          outerwear = nil if temp > HOT_OUTERWEAR_ABOVE_F
        end
        shoes     = pick_shoes(pool, type:, chain:, label:, used:)
        @week_counts[shoes.id] += 1 if shoes

        DaySuggestion.new(
          date: event.date, event_type: displayed, top:, bottom:, dress:, outerwear:, shoes:
        )
      end
    end

    private

    def normalize(str)
      str.to_s.strip.downcase.gsub(/[\s\-]+/, "_")
    end

    def sub_key(g)
      normalize(g.sub_category.presence || g.name)
    end

    def blob(g)
      [ g.category, g.name, g.sub_category, g.material, g.fit_notes, *g.tags ].compact.join(" ")
        .downcase.tr("_", " ")
    end

    def top?(g)
      g.category == "top" && !blazer?(g) && !BOTTOM_SUBCATEGORIES.include?(normalize(g.sub_category))
    end

    # A blazer is outerwear even when an older row still says category "top".
    # Suit jackets stay tops: structured_jacket? also matches those, and a suit
    # jacket is layered under a separate coat.
    def blazer?(g)
      normalize(g.sub_category) == "blazer" || BLAZER_RE.match?(g.name.to_s)
    end

    def outerwear_layer?(g)
      g.category == "outerwear" || blazer?(g)
    end

    def bottom?(g)
      g.category == "bottom" && !TOP_SUBCATEGORIES.include?(normalize(g.sub_category))
    end

    def dress?(g)
      g.category == "dress"
    end

    def gym_allowed?(g)
      b = blob(g)
      return false if SUIT_WORD_RE.match?(b)
      return false if GYM_DRESS_SHOE_RE.match?(b)

      GYM_TAILORING_SUBSTRINGS.none? { b.include?(_1) }
    end

    def structured_jacket?(g)
      b = blob(g)
      b.include?("blazer") || b.include?("sport coat") || b.include?("suit jacket") ||
        (b.include?("suit") && b.include?("jacket"))
    end

    def excluded_for_event?(g, type)
      EXCLUDED_SUBCATEGORIES[type]&.include?(sub_key(g))
    end

    def sleepwear_candidate?(g)
      SLEEPWEAR_RE.match?(g.name.to_s) || SLEEPWEAR_RE.match?(g.sub_category.to_s)
    end

    def color_words(str)
      str.to_s.downcase.strip.split(/[\s,\/\-_]+/).to_set
    end

    def color_word_set(colors)
      colors.each_with_object(Set.new) { |color, words| words.merge(color_words(color)) }
    end

    def color_score(g)
      words = color_words(g.color_primary) | color_words(g.color_secondary)
      return 0.0 if words.empty?

      score = 0.0
      score += COLOR_AVOID_PENALTY if @avoid_words.any? && !(words & @avoid_words).empty?
      score += COLOR_MATCH_BONUS if @fav_words.any? && !(words & @fav_words).empty?
      if @tone == "warm" && !(words & WARM_COLORS).empty?
        score += COLOR_TONE_BONUS
      elsif @tone == "cool" && !(words & COOL_COLORS).empty?
        score += COLOR_TONE_BONUS
      end
      score
    end

    def size_label(measurements)
      return nil unless measurements

      ref = measurements[:chest_cm] || measurements[:waist_cm]
      return nil unless ref

      case ref
      when ..82 then "xs"
      when ..86 then "s"
      when ..90 then "m"
      when ..96 then "l"
      when ..104 then "xl"
      else "xxl"
      end
    end

    def size_band_index(label)
      norm = label.to_s.strip.downcase
      SIZE_BANDS.index { _1.include?(norm) } || -1
    end

    def size_match?(g, label)
      return false if g.size.blank?

      g_band = size_band_index(g.size)
      u_band = size_band_index(label)
      g_band != -1 && u_band != -1 && g_band == u_band
    end

    def apply_gender_filter(garments)
      self.class.wearable(garments, @context.gender)
    end

    def pick(pool, type_fn, chain, used:, event_type:, label:, extra: nil, tiebreak: nil, allow_reuse: true)
      matching = pool.select do |g|
        type_fn.call(g) && !excluded_for_event?(g, event_type) && (extra.nil? || extra.call(g))
      end
      clean_matching = matching.select(&:clean?)
      candidates = clean_matching.any? ? clean_matching : matching
      return nil if candidates.empty?

      scores = candidates.index_with { color_score(_1) }
      candidates.sort_by! do |g|
        tb = tiebreak ? tiebreak.call(g) : 0
        sl = (SLEEPWEAR_EVENTS.include?(event_type) && sleepwear_candidate?(g)) ? 1 : 0
        [ @recently_worn.include?(g.id) ? 1 : 0, sl, @week_counts[g.id], g.times_recommended, tb, -scores[g], g.id ]
      end

      tiers = chain.map(&:to_set) + [ :untagged ]
      tiers.each do |tier|
        subset = if tier == :untagged
          candidates.select { _1.formality.nil? }
        else
          candidates.select { _1.formality.present? && tier.include?(_1.formality) }
        end
        result = pick_from(subset, used:, label:, scores:, allow_reuse:)
        return result if result
      end
      nil
    end

    def pick_from(subset, used:, label:, scores:, allow_reuse:)
      return nil if subset.empty?

      if allow_reuse
        unused = subset.reject { used.include?(_1.id) }
        in_use = subset.select { used.include?(_1.id) }
        best(unused, label:, scores:) || best(in_use, label:, scores:)
      else
        best(subset.reject { used.include?(_1.id) }, label:, scores:)
      end
    end

    def best(items, label:, scores:)
      return nil if items.empty?

      if label
        sized_clean = items.select { size_match?(_1, label) && scores[_1] >= 0 }
        return sized_clean.first if sized_clean.any?

        sized_any = items.select { size_match?(_1, label) }
        return sized_any.first if sized_any.any?
      end

      not_avoided = items.select { scores[_1] >= 0 }
      return not_avoided.first if not_avoided.any?

      items.first
    end

    def pick_outerwear(pool, top:, displayed:, day_index:)
      return nil unless OUTERWEAR_EVENTS.include?(displayed)
      return nil if top && STRUCTURED_TOP_RE.match?(blob(top))

      outer = pool.select { outerwear_layer?(_1) }
      return nil if outer.empty?
      clean_outer = outer.select(&:clean?)
      outer = clean_outer if clean_outer.any?

      if top && (structured_jacket?(top) || STRUCTURED_TOP_RE.match?(blob(top)))
        filtered = outer.reject { structured_jacket?(_1) || blob(_1).include?("blazer") }
        outer = filtered unless filtered.empty?
      end

      sorted = outer.sort_by { [ _1.times_recommended, _1.id ] }
      sorted[day_index % sorted.size]
    end

    def pick_shoes(pool, type:, chain:, label:, used:)
      shoe_pool = pool.select { _1.category == "shoes" }
      return nil if shoe_pool.empty?

      # Issue #8 / #9: like pick, prefer clean shoes; the gym branch and the fallbacks below skip pick.
      clean_shoes = shoe_pool.select(&:clean?)
      shoe_pool = clean_shoes if clean_shoes.any?

      if type == "gym"
        casual = shoe_pool.reject { DRESS_SHOE_RE.match?(blob(_1)) }
        return (casual.first || shoe_pool.min_by { [ _1.times_recommended, _1.id ] })
      end

      picked = pick(shoe_pool, ->(g) { g.category == "shoes" }, chain, used:, event_type: type, label:)
      picked || shoe_pool.min_by { [ _1.times_recommended, _1.id ] }
    end
  end
end
