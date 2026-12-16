# frozen_string_literal: true

module Planner
  class ExplainOutfitJob < ApplicationJob
    queue_as :ai_text

    CRITIQUE_PATTERN = /\b(?:mismatched|uncomfortable|wrong|incomplete)\b/i

    def perform(recommendation_id)
      rec = OutfitRecommendation.includes(:week_plan, :top, :bottom, :dress, :outerwear, :shoes)
                                .find_by(id: recommendation_id)
      return unless rec

      user = rec.week_plan.user
      text, status = explanation_result(rec, user)
      rec.update!(explanation: text, explanation_status: status)
      broadcast_card(rec, user)
      broadcast_intro(rec, user)
    end

    private

    def explanation_result(rec, user)
      return [ nil, "ready" ] if Prompts.missing_top_and_bottom?(rec)

      prompt = Prompts.explanation_prompt(rec)
      facts = Prompts.facts(rec)
      text, used_template = generate_explanation(
        user:, prompt:, facts:, system: Prompts::EXPLANATION_SYSTEM, rec:
      )
      [ text, used_template ? "failed" : "ready" ]
    end

    def generate_explanation(user:, prompt:, facts:, system:, rec:)
      client = Ai::Client.current
      text = client.grounded_text(
        kind: :outfit_explanation, prompt:, facts:, system:, temperature: 0.7, user:
      )
      [ sentence_or_template(text, rec), false ]
    rescue Ai::QuotaExceededError, Ai::DisabledError
      [ template_explanation(rec), true ]
    rescue Ai::Error
      begin
        text = client.generate_text(
          kind: :outfit_explanation,
          prompt: "#{prompt}\n#{facts.map { |f| f[:text] || f["text"] }.join("\n")}",
          system:,
          temperature: 0.7,
          max_output_tokens: 120,
          user:
        )
        [ sentence_or_template(text, rec), false ]
      rescue Ai::Error
        [ template_explanation(rec), true ]
      end
    end

    def sentence_or_template(text, rec)
      return template_explanation(rec) if critique?(text)

      first_sentence(text)
    end

    def critique?(text)
      text.to_s.match?(CRITIQUE_PATTERN)
    end

    def first_sentence(text)
      text.to_s.strip.split(/(?<=[.!?])\s+/).first.to_s.presence || text.to_s.strip
    end

    def template_explanation(rec)
      day_name = rec.date.strftime("%A")
      event = rec.event_type.tr("_", " ")
      occasion = rec.segment_label.present? ? "#{day_name} (#{rec.segment_label})" : "#{day_name} #{event}"
      "For your #{occasion}, we've put together the best available pieces from your wardrobe."
    end

    def broadcast_card(rec, user)
      rec.reload
      forecast = Planner::Weather.current_for(user)
      Turbo::StreamsChannel.broadcast_replace_to(
        [ user, :planner ],
        target: ActionView::RecordIdentifier.dom_id(rec),
        partial: "outfits/day_card",
        locals: { rec:, forecast: }
      )
      # Issue #8: the same outfit on the /outfits/today timeline.
      Turbo::StreamsChannel.broadcast_replace_to(
        [ user, :planner ],
        target: ActionView::RecordIdentifier.dom_id(rec, :timeline),
        partial: "today_outfits/segment",
        locals: { outfit: rec, forecast:, marker: timeline_marker?(rec) }
      )
    end

    def broadcast_intro(rec, user)
      plan = rec.week_plan
      return if plan.explanations_still_streaming?

      Turbo::StreamsChannel.broadcast_replace_to(
        [ user, :planner ],
        target: "onboarding_week_intro",
        partial: "onboarding/week_intro",
        locals: { week_plan: plan }
      )
    end

    def timeline_marker?(rec)
      rec.week_plan.outfit_recommendations.where(date: rec.date).many?
    end
  end
end
