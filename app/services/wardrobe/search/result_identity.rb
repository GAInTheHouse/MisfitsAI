# frozen_string_literal: true

module Wardrobe
  module Search
    # Keys that say two Google Images rows are the same product.
    #
    # product_key is the link with the scheme, a leading "www.", a trailing slash, the fragment, and
    # tracking params ignored. Any other query param stays, so sku and color keep products apart.
    # A missing or invalid link has no key, and those rows do not share a bucket.
    #
    # seo_key matches a squished, case-insensitive page title on the same host, and only when that
    # title looks like an SEO title: it starts with "Buy ", ends with "Online", contains " | ",
    # or is at least 48 characters. A short name such as "White shirt" has no seo key.
    class ResultIdentity
      TRACKING_PARAMS = %w[gclid fbclid srsltid ved gws_rd].freeze
      SEO_TITLE_LENGTH = 48

      def self.product_key(result)
        new(result).product_key
      end

      def self.seo_key(result)
        new(result).seo_key
      end

      def initialize(result)
        @result = result
      end

      def product_key
        uri = http_uri
        return unless uri

        query = canonical_query(uri)
        return if query.nil?

        "#{normalized_host(uri)}#{normalized_path(uri)}#{query}"
      end

      def seo_key
        title = raw_title
        return unless seo_title?(title)

        host = normalized_host(http_uri)
        return if host.blank?

        "#{host}\n#{title.downcase}"
      end

      private

      def raw_title
        @result["title"].to_s.squish
      end

      def seo_title?(title)
        title.start_with?("Buy ") || title.end_with?("Online") ||
          title.include?(" | ") || title.length >= SEO_TITLE_LENGTH
      end

      def http_uri
        value = @result["link"]
        return unless value.is_a?(String) && value.present?

        uri = URI.parse(value)
        uri if uri.is_a?(URI::HTTP) && uri.host.present?
      rescue URI::InvalidURIError, ArgumentError
        nil
      end

      def normalized_host(uri)
        uri&.host.to_s.downcase.delete_prefix("www.").presence
      end

      def normalized_path(uri)
        uri.path.to_s.sub(%r{/+\z}, "")
      end

      # nil means the query string could not be read, so the link is not a usable product key.
      # "" means there is no query left after tracking params are removed.
      def canonical_query(uri)
        return "" if uri.query.blank?

        pairs = URI.decode_www_form(uri.query).reject { |key, _| tracking_param?(key) }
        return "" if pairs.empty?

        "?#{URI.encode_www_form(pairs.sort)}"
      rescue ArgumentError
        nil
      end

      def tracking_param?(key)
        name = key.to_s.downcase
        name.start_with?("utm_") || TRACKING_PARAMS.include?(name)
      end
    end
  end
end
