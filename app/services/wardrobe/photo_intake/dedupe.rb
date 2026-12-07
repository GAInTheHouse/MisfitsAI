# frozen_string_literal: true

module Wardrobe
  module PhotoIntake
    # Collapses the same physical garment seen in more than one photo, and drops anything the wardrobe
    # already has (issue #12). Same category, color, name, and pattern count as the same item.
    class Dedupe
      def self.call(items, user:, drop_owned: true)
        fresh = items.group_by { |item| key(item) }.map { |_key, group| group.max_by { |item| item["confidence"].to_f } }
        return fresh unless drop_owned

        fresh.reject { |item| owned?(item, user) }
      end

      def self.key(item)
        [ item["category"].to_s, item["color_primary"].to_s, item["name"].to_s.downcase, item["pattern"].to_s ]
      end

      def self.owned?(item, user)
        user.garments.any? do |garment|
          garment.category.to_s == item["category"].to_s &&
            garment.color_primary.to_s == item["color_primary"].to_s &&
            garment.pattern.to_s == item["pattern"].to_s &&
            garment.name.to_s.downcase == item["name"].to_s.downcase
        end
      end
      private_class_method :key, :owned?
    end
  end
end
