# frozen_string_literal: true

module WeatherHelper
  RAINY_CONDITION = /\A(rain|drizzle|thunderstorm)\z/i
  SHORTS_NAME = /\bshorts\b/i
  COOL_TEMP_F = 60

  # A deterministic note when the recommended bottom is shorts on a rainy or cool day.
  # The picker is unchanged; this only explains the recommendation already chosen.
  def shorts_weather_note(bottom:, forecast:)
    data = live_forecast(forecast)
    return if data.nil? || !shorts_bottom?(bottom)
    return unless rainy_or_cool?(data)

    "#{data[:condition]}, #{data[:temp_f]}°F — shorts are a light pick for this weather."
  end

  private

  def live_forecast(forecast)
    return unless forecast.is_a?(Hash)

    data = forecast.with_indifferent_access
    data if data[:fallback] == false
  end

  def shorts_bottom?(bottom)
    return false if bottom.nil?
    return false unless bottom.category == "bottom"

    Garment.normalize_kind(bottom.sub_category) == "shorts" || bottom.name.to_s.match?(SHORTS_NAME)
  end

  def rainy_or_cool?(data)
    data[:condition].to_s.match?(RAINY_CONDITION) || cool?(data[:temp_f])
  end

  def cool?(temp_f)
    return false if temp_f.nil?

    temp_f.to_f <= COOL_TEMP_F
  end
end
