# frozen_string_literal: true

module Wardrobe
  module Search
    # Turns a retailer page title into a short product name. A leading "Buy ", a trailing "Online",
    # a trailing ellipsis, and a final " | Retailer" segment come off. A suffix that names a garment
    # stays ("Levi's | 501 Jeans"). Case is left as written, and the string is not parsed as HTML.
    class ProductTitle
      TRAILING_ELLIPSIS = /(?:\.{3}|…)+\z/

      def self.clean(title)
        raw = title.to_s
        cleaned = strip_markers(strip_retailer_suffix(raw.squish)).squish
        cleaned.empty? ? raw.squish : cleaned
      end

      def self.strip_retailer_suffix(title)
        head, separator, tail = title.rpartition(" | ")
        return title if separator.empty? || garment_noun?(tail)

        head
      end
      private_class_method :strip_retailer_suffix

      # Repeat so a second clean is a no-op: "Buy Buy … Online" loses every marker in one call.
      def self.strip_markers(title)
        previous = nil
        current = title
        until current == previous
          previous = current
          current = current.delete_prefix("Buy ").sub(TRAILING_ELLIPSIS, "").delete_suffix("Online")
        end
        current
      end
      private_class_method :strip_markers

      def self.garment_noun?(text)
        blob = text.to_s.downcase
        WordLists::GARMENT_NOUNS.any? { FilterAndRank.token_match?(blob, _1) }
      end
      private_class_method :garment_noun?
    end
  end
end
