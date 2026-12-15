# frozen_string_literal: true

module Planner
  module Prompts
    EXPLANATION_SYSTEM = <<~TEXT.strip
      You are a concise, friendly personal stylist. Write exactly one sentence explaining why the selected outfit suits the occasion. The look may be a one-piece outfit (e.g. a dress or jumpsuit) or separates; describe what works. Do not start the sentence with 'I' or repeat the day or event type word-for-word. Never describe the outfit as mismatched, uncomfortable, wrong, or incomplete.
    TEXT

    # Slots the engine dresses with a formality chain. Outerwear is chosen by event and forecast.
    FORMALITY_SLOTS = %w[top bottom dress shoes].freeze
    FALLBACK_INSTRUCTION = "This outfit is the best available casual option. Do not call it perfect or ideal for the occasion."

    module_function

    def event_label(event_type)
      ::Options.fetch(:event_types).find { _1[:key] == event_type }&.dig(:label) ||
        event_type.to_s.tr("_", " ").capitalize
    end

    def facts(rec)
      labels = []
      labels << fact_for("Outerwear", rec.outerwear)
      labels << fact_for("Top", rec.top)
      labels << fact_for("Dress", rec.dress)
      labels << fact_for("Bottom", rec.bottom)
      labels << fact_for("Shoes", rec.shoes)

      unless rec.dress || rec.top
        labels << "Top: no suitable item found"
      end
      unless rec.dress || rec.bottom
        labels << "Bottom: no suitable item found"
      end

      labels.compact.map { |text| { text:, title: text.split(":", 2).first } }
    end

    def missing_top_and_bottom?(rec)
      rec.dress.nil? && rec.top.nil? && rec.bottom.nil?
    end

    def fact_for(label, garment)
      return nil unless garment

      parts = [
        GarmentDisplay.display_name(garment),
        garment.color_primary,
        garment.formality&.tr("_", "-"),
        garment.material
      ].compact
      "#{label}: #{parts.join(' — ')}"
    end

    def explanation_prompt(rec)
      day_name = rec.date.strftime("%A")
      event = event_label(rec.event_type)
      parts = [ "Day: #{day_name}" ]
      parts << "Time: #{rec.segment_label}" if rec.segment_label.present? # issue #8: one of several outfits
      parts << "Event: #{event}"
      prompt = "#{parts.join(' | ')}. Write the one-sentence explanation for this outfit."
      prompt = "#{prompt} It is an outfit change: #{rec.change_reason}" if rec.change_reason.present?
      prompt = "#{prompt} #{FALLBACK_INSTRUCTION}" if preferred_formality_missing?(rec)
      prompt
    end

    # True when the closet had nothing in the occasion's first formality tier. A casual piece
    # chosen while a dressier option sat unused is not a fallback.
    def preferred_formality_missing?(rec)
      displayed = rec.event_type.to_s
      type = displayed == "none" ? "casual" : displayed
      chain = RecommendationEngine::FORMALITY_CHAINS.fetch(type, RecommendationEngine::FALLBACK_CHAIN)
      preferred = Array(chain.first)
      return false if preferred.empty?

      user = rec.week_plan.user
      garments = RecommendationEngine.wearable(user.garments.visible.to_a, user.profile&.gender)
      garments.none? { FORMALITY_SLOTS.include?(_1.category) && preferred.include?(_1.formality) }
    end
  end
end
