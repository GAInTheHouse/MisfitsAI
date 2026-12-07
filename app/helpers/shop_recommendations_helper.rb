# frozen_string_literal: true

module ShopRecommendationsHelper
  def shop_category_svg(category)
    svg = case category.to_s
    when "shoes"
      <<~SVG
        <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Shoes illustration">
          <rect width="240" height="160" fill="#f3f4f6"/>
          <path d="M36 116 H204 V124 H36 Z" fill="#1f2937"/>
          <path d="M40 116 L40 104 L68 72 L102 72 L126 96 L200 104 L200 116 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
          <path d="M92 72 L116 56 L136 94" fill="none" stroke="#374151" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>
          <line x1="104" y1="78" x2="116" y2="74" stroke="#1f2937" stroke-width="2.5" stroke-linecap="round"/>
          <line x1="110" y1="86" x2="122" y2="82" stroke="#1f2937" stroke-width="2.5" stroke-linecap="round"/>
        </svg>
      SVG
    when "bottom"
      <<~SVG
        <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Bottom illustration">
          <rect width="240" height="160" fill="#f3f4f6"/>
          <path d="M76 22 H164 L172 138 H128 L120 68 L112 138 H68 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
          <line x1="76" y1="34" x2="164" y2="34" stroke="#374151" stroke-width="3"/>
          <line x1="94" y1="36" x2="94" y2="62" stroke="#374151" stroke-width="2.5"/>
          <line x1="146" y1="36" x2="146" y2="62" stroke="#374151" stroke-width="2.5"/>
          <line x1="90" y1="66" x2="86" y2="134" stroke="#9ca3af" stroke-width="2"/>
          <line x1="150" y1="66" x2="154" y2="134" stroke="#9ca3af" stroke-width="2"/>
        </svg>
      SVG
    when "top"
      <<~SVG
        <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Top illustration">
          <rect width="240" height="160" fill="#f3f4f6"/>
          <path d="M74 28 H98 C104 42 136 42 142 28 H166 L196 96 L172 106 L158 68 L158 136 H82 L82 68 L68 106 L44 96 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
          <line x1="82" y1="126" x2="158" y2="126" stroke="#9ca3af" stroke-width="2.5"/>
        </svg>
      SVG
    when "accessory"
      <<~SVG
        <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Accessory illustration">
          <rect width="240" height="160" fill="#f3f4f6"/>
          <rect x="104" y="16" width="32" height="30" rx="4" fill="#d1d5db" stroke="#1f2937" stroke-width="3.5"/>
          <rect x="104" y="114" width="32" height="30" rx="4" fill="#d1d5db" stroke="#1f2937" stroke-width="3.5"/>
          <circle cx="120" cy="80" r="34" fill="#ffffff" stroke="#1f2937" stroke-width="4"/>
          <line x1="120" y1="80" x2="120" y2="58" stroke="#1f2937" stroke-width="3" stroke-linecap="round"/>
          <line x1="120" y1="80" x2="138" y2="80" stroke="#374151" stroke-width="3" stroke-linecap="round"/>
        </svg>
      SVG
    when "dress"
      <<~SVG
        <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Dress illustration">
          <rect width="240" height="160" fill="#f3f4f6"/>
          <path d="M88 22 H104 L120 44 L136 22 H152 L144 68 L174 138 H66 L96 68 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
          <line x1="96" y1="68" x2="144" y2="68" stroke="#374151" stroke-width="3"/>
        </svg>
      SVG
    else
      <<~SVG
        <svg viewBox="0 0 240 160" class="w-full h-full" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Outerwear blazer illustration">
          <rect width="240" height="160" fill="#f3f4f6"/>
          <path d="M72 24 H168 L194 102 L170 110 L158 66 L158 138 H82 L82 66 L70 110 L46 102 Z" fill="#e5e7eb" stroke="#1f2937" stroke-width="4" stroke-linejoin="round"/>
          <polyline points="120,24 98,66 120,138" fill="none" stroke="#374151" stroke-width="3" stroke-linejoin="round"/>
          <polyline points="120,24 142,66 120,138" fill="none" stroke="#374151" stroke-width="3" stroke-linejoin="round"/>
          <circle cx="127" cy="96" r="2.5" fill="#1f2937"/>
          <circle cx="127" cy="114" r="2.5" fill="#1f2937"/>
        </svg>
      SVG
    end
    svg.html_safe
  end
end
