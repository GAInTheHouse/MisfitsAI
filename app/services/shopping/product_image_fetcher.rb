# frozen_string_literal: true

require "net/http"
require "json"

module Shopping
  class ProductImageFetcher
    ENDPOINT = URI("https://google.serper.dev/shopping")
    TIMEOUT_SECONDS = 4
    CACHE_TTL = 7.days

    def self.fetch(brand:, name:, color: nil)
      new(brand: brand, name: name, color: color).fetch
    end

    def initialize(brand:, name:, color: nil)
      @brand = brand.to_s.strip
      @name = name.to_s.strip
      @color = color.to_s.strip
    end

    def fetch
      return nil if Rails.env.test? && ENV["ALLOW_SERPER_IN_TEST"] != "true"

      api_key = ENV["SERPER_API_KEY"].to_s.strip
      return nil if api_key.blank? || query.blank?

      Rails.cache.fetch(cache_key, expires_in: CACHE_TTL, skip_nil: true) do
        request_thumbnail(api_key)
      end
    rescue StandardError => e
      Rails.logger.warn("[Shopping::ProductImageFetcher] #{e.class}: #{e.message}")
      nil
    end

    private

    def query
      [ @brand, @color, @name ].reject(&:blank?).join(" ")
    end

    def cache_key
      "shopping:product_image:v1:#{query.downcase.gsub(/\s+/, "-")}"
    end

    def request_thumbnail(api_key)
      http = Net::HTTP.new(ENDPOINT.host, ENDPOINT.port)
      http.use_ssl = true
      http.open_timeout = TIMEOUT_SECONDS
      http.read_timeout = TIMEOUT_SECONDS

      req = Net::HTTP::Post.new(ENDPOINT)
      req["X-API-KEY"] = api_key
      req["Content-Type"] = "application/json"
      req.body = { q: query, num: 3 }.to_json

      res = http.request(req)
      return nil unless res.is_a?(Net::HTTPSuccess)

      items = JSON.parse(res.body)["shopping"] || []
      items.each do |item|
        url = item["imageUrl"].to_s.strip
        return url if url.start_with?("https://", "http://")
      end

      nil
    end
  end
end
