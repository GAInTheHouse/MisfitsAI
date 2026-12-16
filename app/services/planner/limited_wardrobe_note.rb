# frozen_string_literal: true

module Planner
  # Describes this week's outfits, not the closet inventory. A slot repeats only when its
  # single visible garment is on every recommendation. A jacket the planner left off is named
  # and explained with the engine's event list and heat threshold.
  class LimitedWardrobeNote
    SLOTS = %w[top bottom outerwear shoes].freeze
    SLOT_NOUNS = {
      "top" => "top",
      "bottom" => "bottom",
      "outerwear" => "outerwear piece",
      "shoes" => "pair of shoes"
    }.freeze
    # Presentation for the event keys the engine already knows. Membership comes from
    # RecommendationEngine::OUTERWEAR_EVENTS, not from this hash.
    EVENT_PHRASES = {
      "work_meeting" => "work meetings",
      "casual" => "casual days",
      "date_night" => "date night",
      "gym" => "the gym",
      "none" => "days with no major event"
    }.freeze
    TITLE = "Limited wardrobe — expect repeats"

    Slot = Data.define(:state, :category, :garment)

    def self.call(garments:, recommendations:, gender:)
      return nil if recommendations.blank?

      note = new(garments:, recommendations:, gender:)
      note if note.body.present?
    end

    def initialize(garments:, recommendations:, gender:)
      @garments = garments.to_a
      @recommendations = recommendations.to_a
      @gender = gender
    end

    def title
      TITLE if repeats?
    end

    def repeats?
      repeating.any?
    end

    def body
      [ repeat_sentence, *omitted_sentences ].compact.join(" ")
    end

    private

    def repeat_sentence
      return if repeating.empty?

      nouns = repeating.map { SLOT_NOUNS.fetch(_1.category) }
      names = repeating.map { GarmentDisplay.display_name(_1.garment) }
      verb = repeating.one? ? "is" : "are"
      "Your only #{nouns.to_sentence} — #{names.to_sentence} — #{verb} in every outfit this week."
    end

    def omitted_sentences
      omitted.map { omitted_sentence(_1) }
    end

    def omitted_sentence(slot)
      name = GarmentDisplay.display_name(slot.garment)
      if slot.category == "outerwear" && wearable?(slot.garment)
        "Your #{name} is not in these outfits. #{outerwear_reason}"
      elsif wearable?(slot.garment)
        "Your only #{SLOT_NOUNS.fetch(slot.category)} — #{name} — is not in every outfit this week."
      else
        "Your #{name} is not in these outfits."
      end
    end

    def repeating
      @repeating ||= slots.select { _1.state == :repeats }
    end

    def omitted
      @omitted ||= slots.reject { _1.state == :repeats }
    end

    def slots
      @slots ||= SLOTS.filter_map { classify(_1) }
    end

    def classify(category)
      matches = @garments.select { _1.category == category }
      return unless matches.one?

      garment = matches.first
      state = if wearable?(garment)
        on_every?(category, garment) ? :repeats : :left_off
      else
        :unused
      end
      Slot.new(state:, category:, garment:)
    end

    def wearable?(garment)
      RecommendationEngine.wearable([ garment ], @gender).any?
    end

    def on_every?(category, garment)
      @recommendations.all? { _1.public_send(category)&.id == garment.id }
    end

    def outerwear_reason
      hot = RecommendationEngine::HOT_OUTERWEAR_ABOVE_F
      added = phrase_list(event_keys.select { RecommendationEngine::OUTERWEAR_EVENTS.include?(_1) })
      left_off = phrase_list(event_keys.reject { RecommendationEngine::OUTERWEAR_EVENTS.include?(_1) })
      "A jacket is added for #{added}. " \
        "It is left off for #{left_off}, and whenever it is hotter than #{hot}°F."
    end

    def phrase_list(keys)
      keys.map { |key| EVENT_PHRASES.fetch(key) { Prompts.event_label(key).downcase } }.to_sentence
    end

    def event_keys
      ::Options.fetch(:event_types).map { _1[:key].to_s }
    end
  end
end
