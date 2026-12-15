# frozen_string_literal: true

module ShopRecommendationsHelper
  # Category slugs from older rows, and the shape key stored on each catalog option.
  SHAPE_ALIASES = {
    "sneakers" => "sneaker",
    "loafers" => "loafer",
    "shoes" => "loafer",
    "outerwear" => "blazer",
    "trousers" => "trouser",
    "bottom" => "trouser",
    "top" => "sweater",
    "accessory" => "watch"
  }.freeze

  def shop_item_svg(shape)
    svg = case SHAPE_ALIASES.fetch(shape.to_s, shape.to_s)
    when "sneaker" then sneaker_svg
    when "loafer" then loafer_svg
    when "blazer" then blazer_svg
    when "coat" then coat_svg
    when "trouser" then trouser_svg
    when "sweater" then sweater_svg
    when "belt" then belt_svg
    when "watch" then watch_svg
    when "hoops" then hoops_svg
    when "dress" then dress_svg
    else blazer_svg
    end
    svg.html_safe
  end

  # Saved rows from before shape keys still name the product. Match that name
  # so the drawing updates on the next page load, before Refresh Recommendations.
  def shop_option_svg(option, fallback_category = nil)
    shop_item_svg(resolved_shape(option) || fallback_category)
  end

  def shop_category_svg(category)
    shop_item_svg(category)
  end

  private

  def resolved_shape(option)
    shape = option["shape"].presence || option[:shape].presence
    return shape if shape.present?

    catalog_shape_by_name[option["name"].presence || option[:name].presence]
  end

  def catalog_shape_by_name
    @catalog_shape_by_name ||= Shopping::Catalog.all.each_with_object({}) do |item, map|
      Array(item[:options]).each do |opt|
        map[opt["name"]] = opt["shape"] if opt["name"].present? && opt["shape"].present?
      end
    end
  end

  def sneaker_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Sneaker illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M28 118 H214 V140 H28 Z" fill="#1f2937"/>
        <path d="M44 118 L52 92 L86 84 L168 86 L204 104 L208 118 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <path d="M168 86 C184 70 204 74 204 104" fill="none" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <path d="M86 84 L96 64 L140 62 L164 86" fill="none" stroke="#374151" stroke-width="3" stroke-linejoin="round"/>
        <line x1="100" y1="96" x2="112" y2="108" stroke="#1f2937" stroke-width="3" stroke-linecap="round"/>
        <line x1="118" y1="94" x2="130" y2="108" stroke="#1f2937" stroke-width="3" stroke-linecap="round"/>
        <line x1="136" y1="94" x2="148" y2="108" stroke="#1f2937" stroke-width="3" stroke-linecap="round"/>
      </svg>
    SVG
  end

  def loafer_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Loafer illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M36 116 H204 V124 H36 Z" fill="#1f2937"/>
        <path d="M40 116 L40 104 L68 72 L102 72 L126 96 L200 104 L200 116 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <path d="M92 72 L116 56 L136 94" fill="none" stroke="#374151" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
        <line x1="104" y1="78" x2="116" y2="74" stroke="#1f2937" stroke-width="2.5" stroke-linecap="round"/>
        <line x1="110" y1="86" x2="122" y2="82" stroke="#1f2937" stroke-width="2.5" stroke-linecap="round"/>
      </svg>
    SVG
  end

  def blazer_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Blazer illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M72 24 H168 L194 102 L170 110 L158 66 L158 138 H82 L82 66 L70 110 L46 102 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <polyline points="120,24 98,66 120,138" fill="none" stroke="#374151" stroke-width="3" stroke-linejoin="round"/>
        <polyline points="120,24 142,66 120,138" fill="none" stroke="#374151" stroke-width="3" stroke-linejoin="round"/>
        <circle cx="127" cy="96" r="2.5" fill="#1f2937"/>
        <circle cx="127" cy="114" r="2.5" fill="#1f2937"/>
      </svg>
    SVG
  end

  def coat_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Coat illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M70 18 H170 L200 70 L172 80 L156 48 L160 148 H80 L84 48 L68 80 L40 70 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <path d="M108 18 L120 38 L132 18" fill="none" stroke="#374151" stroke-width="3" stroke-linejoin="round"/>
        <line x1="86" y1="100" x2="154" y2="100" stroke="#374151" stroke-width="3"/>
        <rect x="146" y="94" width="14" height="12" rx="2" fill="none" stroke="#1f2937" stroke-width="2.5"/>
      </svg>
    SVG
  end

  def trouser_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Trousers illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M76 22 H164 L172 138 H128 L120 68 L112 138 H68 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <line x1="76" y1="34" x2="164" y2="34" stroke="#374151" stroke-width="3"/>
        <line x1="94" y1="36" x2="94" y2="62" stroke="#374151" stroke-width="2.5"/>
        <line x1="146" y1="36" x2="146" y2="62" stroke="#374151" stroke-width="2.5"/>
        <line x1="90" y1="66" x2="86" y2="134" stroke="#9ca3af" stroke-width="2"/>
        <line x1="150" y1="66" x2="154" y2="134" stroke="#9ca3af" stroke-width="2"/>
      </svg>
    SVG
  end

  def sweater_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Sweater illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M74 28 H98 C104 42 136 42 142 28 H166 L196 96 L172 106 L158 68 L158 136 H82 L82 68 L68 106 L44 96 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <line x1="82" y1="122" x2="158" y2="122" stroke="#9ca3af" stroke-width="2.5"/>
        <line x1="82" y1="128" x2="158" y2="128" stroke="#9ca3af" stroke-width="2.5"/>
        <line x1="82" y1="134" x2="158" y2="134" stroke="#9ca3af" stroke-width="2.5"/>
      </svg>
    SVG
  end

  def belt_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Belt illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <rect x="28" y="68" width="184" height="24" rx="4" fill="#e5e7eb" stroke="#1f2937" stroke-width="4"/>
        <rect x="92" y="52" width="56" height="56" rx="6" fill="#ffffff" stroke="#1f2937" stroke-width="4"/>
        <rect x="104" y="64" width="32" height="32" rx="3" fill="none" stroke="#1f2937" stroke-width="3"/>
        <line x1="120" y1="80" x2="168" y2="80" stroke="#1f2937" stroke-width="3" stroke-linecap="round"/>
        <circle cx="168" cy="80" r="3" fill="#1f2937"/>
      </svg>
    SVG
  end

  def watch_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Watch illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <rect x="104" y="16" width="32" height="30" rx="4" fill="#d1d5db" stroke="#1f2937" stroke-width="3.5"/>
        <rect x="104" y="114" width="32" height="30" rx="4" fill="#d1d5db" stroke="#1f2937" stroke-width="3.5"/>
        <circle cx="120" cy="80" r="34" fill="#ffffff" stroke="#1f2937" stroke-width="4"/>
        <line x1="120" y1="80" x2="120" y2="58" stroke="#1f2937" stroke-width="3" stroke-linecap="round"/>
        <line x1="120" y1="80" x2="138" y2="80" stroke="#374151" stroke-width="3" stroke-linecap="round"/>
      </svg>
    SVG
  end

  def hoops_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Hoops illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <circle cx="84" cy="86" r="28" fill="none" stroke="#1f2937" stroke-width="8"/>
        <circle cx="156" cy="86" r="28" fill="none" stroke="#1f2937" stroke-width="8"/>
        <circle cx="84" cy="52" r="4" fill="#1f2937"/>
        <circle cx="156" cy="52" r="4" fill="#1f2937"/>
      </svg>
    SVG
  end

  def dress_svg
    <<~SVG
      <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Dress illustration">
        <rect width="240" height="160" fill="#f3f4f6"/>
        <path d="M88 22 H104 L120 44 L136 22 H152 L144 68 L174 138 H66 L96 68 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
        <line x1="96" y1="68" x2="144" y2="68" stroke="#374151" stroke-width="3"/>
      </svg>
    SVG
  end
end
