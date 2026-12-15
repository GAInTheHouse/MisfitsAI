# frozen_string_literal: true

module Ai
  # Google caps Gemini image generation at about 2 requests a minute per project. That cap is a system
  # limit and cannot be raised. Image jobs ask here how long to wait before the next call.
  class ImageCallPacer
    DEFAULT_INTERVAL_SECONDS = 35

    def self.wait_remaining
      interval = ENV.fetch("IMAGE_GEN_SPACING_SEC", DEFAULT_INTERVAL_SECONDS).to_f
      return 0 unless interval.positive?

      last = AiCall.where(kind: Kinds::IMAGE_OUTPUT).maximum(:created_at)
      return 0 unless last

      remaining = interval - (Time.current - last)
      remaining.positive? ? remaining.ceil : 0
    end
  end
end
