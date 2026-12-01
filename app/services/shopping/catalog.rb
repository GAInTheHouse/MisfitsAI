# frozen_string_literal: true

module Shopping
  class Catalog
    ITEMS = [
      {
        gap_key: "black_blazer",
        title: "Structured Black Blazer",
        category: "outerwear",
        sub_category: "blazer",
        color_primary: "black",
        formality: "business",
        seasonality: "all_season",
        occasions: %w[work_meeting date_night],
        base_impact: 90,
        matcher: ->(g) { g.category == "outerwear" && %w[business formal smart_casual].include?(g.formality) && %w[black navy charcoal grey gray].include?(g.color_primary) },
        options: [
          {
            "brand" => "Everlane",
            "name" => "The Oversized Wool Blazer",
            "price_cents" => 19800,
            "currency" => "USD",
            "color" => "black",
            "gender" => "women",
            "styles" => %w[minimalist classic business],
            "url" => "https://www.everlane.com/search?q=black+blazer",
            "image_url" => "https://images.unsplash.com/photo-1591047139829-d91aecb6caea?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Banana Republic",
            "name" => "Tailored Italian Wool Blazer",
            "price_cents" => 24000,
            "currency" => "USD",
            "color" => "black",
            "gender" => "unisex",
            "styles" => %w[classic business smart_casual],
            "url" => "https://bananarepublic.gap.com/browse/search.do?searchText=black+blazer",
            "image_url" => "https://images.unsplash.com/photo-1507679799987-c73779587ccf?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Uniqlo",
            "name" => "Miracle Air Tailored Jacket",
            "price_cents" => 7990,
            "currency" => "USD",
            "color" => "black",
            "gender" => "men",
            "styles" => %w[minimalist smart_casual business],
            "url" => "https://www.uniqlo.com/us/en/search?q=black+blazer",
            "image_url" => "https://images.unsplash.com/photo-1594938298603-c8148c4dae35?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Zara",
            "name" => "Structured Double-Breasted Blazer",
            "price_cents" => 11900,
            "currency" => "USD",
            "color" => "black",
            "gender" => "unisex",
            "styles" => %w[modern chic business],
            "url" => "https://www.zara.com/us/en/search?searchTerm=black+blazer",
            "image_url" => "https://images.unsplash.com/photo-1548624313-0396c75e4b1a?auto=format&fit=crop&w=800&q=80"
          }
        ]
      },
      {
        gap_key: "white_sneakers",
        title: "Clean White Leather Sneakers",
        category: "shoes",
        sub_category: "sneakers",
        color_primary: "white",
        formality: "casual",
        seasonality: "all_season",
        occasions: %w[casual date_night],
        base_impact: 88,
        matcher: ->(g) { g.category == "shoes" && %w[white cream beige].include?(g.color_primary) && %w[casual smart_casual].include?(g.formality) },
        options: [
          {
            "brand" => "Veja",
            "name" => "Campo Chromefree Leather Sneaker",
            "price_cents" => 17500,
            "currency" => "USD",
            "color" => "white",
            "gender" => "unisex",
            "styles" => %w[minimalist casual streetwear],
            "url" => "https://www.veja-store.com/en_us/search?q=campo+white",
            "image_url" => "https://images.unsplash.com/photo-1549298916-b41d501d3772?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Adidas",
            "name" => "Stan Smith Classic White",
            "price_cents" => 10000,
            "currency" => "USD",
            "color" => "white",
            "gender" => "unisex",
            "styles" => %w[casual classic athleisure],
            "url" => "https://www.adidas.com/us/search?q=stan+smith+white",
            "image_url" => "https://images.unsplash.com/photo-1600185365926-3a2ce3cdb9eb?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Thursday Boot Co.",
            "name" => "Premier Low Top White",
            "price_cents" => 12900,
            "currency" => "USD",
            "color" => "white",
            "gender" => "unisex",
            "styles" => %w[minimalist smart_casual],
            "url" => "https://thursdayboots.com/search?q=premier+low+top+white",
            "image_url" => "https://images.unsplash.com/photo-1525966222134-fcfa99b8ae77?auto=format&fit=crop&w=800&q=80"
          }
        ]
      },
      {
        gap_key: "business_shoes",
        title: "Polished Dress Loafers",
        category: "shoes",
        sub_category: "loafers",
        color_primary: "black",
        formality: "business",
        seasonality: "all_season",
        occasions: %w[work_meeting date_night],
        base_impact: 84,
        matcher: ->(g) { g.category == "shoes" && %w[business formal].include?(g.formality) },
        options: [
          {
            "brand" => "Cole Haan",
            "name" => "Pinch Penny Loafer",
            "price_cents" => 16000,
            "currency" => "USD",
            "color" => "black",
            "gender" => "unisex",
            "styles" => %w[classic business smart_casual],
            "url" => "https://www.colehaan.com/search?q=penny+loafer",
            "image_url" => "https://images.unsplash.com/photo-1614252235316-8c857d38b5f4?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "G.H. Bass",
            "name" => "Weejuns Larson Leather Loafer",
            "price_cents" => 17500,
            "currency" => "USD",
            "color" => "black",
            "gender" => "unisex",
            "styles" => %w[classic preppy business],
            "url" => "https://www.ghbass.com/search?q=larson+loafer",
            "image_url" => "https://images.unsplash.com/photo-1533867617858-e7b97e060509?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Madewell",
            "name" => "The Bradley Lugsole Loafer",
            "price_cents" => 15800,
            "currency" => "USD",
            "color" => "black",
            "gender" => "women",
            "styles" => %w[modern smart_casual business],
            "url" => "https://www.madewell.com/search?q=loafer",
            "image_url" => "https://images.unsplash.com/photo-1560343090-f0409e92791a?auto=format&fit=crop&w=800&q=80"
          }
        ]
      },
      {
        gap_key: "neutral_outerwear",
        title: "Neutral Trench or Wool Coat",
        category: "outerwear",
        sub_category: "coat",
        color_primary: "beige",
        formality: "smart_casual",
        seasonality: "cold",
        occasions: %w[work_meeting date_night casual],
        base_impact: 82,
        matcher: ->(g) { g.category == "outerwear" && %w[beige camel tan khaki navy black grey gray].include?(g.color_primary) },
        options: [
          {
            "brand" => "Uniqlo",
            "name" => "Relaxed Tailored Trench Coat",
            "price_cents" => 12990,
            "currency" => "USD",
            "color" => "beige",
            "gender" => "unisex",
            "styles" => %w[minimalist classic],
            "url" => "https://www.uniqlo.com/us/en/search?q=trench+coat",
            "image_url" => "https://images.unsplash.com/photo-1539533018447-63fcce2678e3?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "COS",
            "name" => "Belted Double-Faced Wool Coat",
            "price_cents" => 29000,
            "currency" => "USD",
            "color" => "camel",
            "gender" => "unisex",
            "styles" => %w[minimalist modern chic],
            "url" => "https://www.cos.com/en_usd/search.html?q=wool+coat",
            "image_url" => "https://images.unsplash.com/photo-1544022613-e87ca75a784a?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "J.Crew",
            "name" => "Icon Trench in Water-Repellent Cotton",
            "price_cents" => 24800,
            "currency" => "USD",
            "color" => "beige",
            "gender" => "unisex",
            "styles" => %w[classic preppy smart_casual],
            "url" => "https://www.jcrew.com/r/search/?q=trench+coat",
            "image_url" => "https://images.unsplash.com/photo-1520975954732-35dd22299614?auto=format&fit=crop&w=800&q=80"
          }
        ]
      },
      {
        gap_key: "tailored_trousers",
        title: "Tailored Neutral Trousers",
        category: "bottom",
        sub_category: "trousers",
        color_primary: "navy",
        formality: "business",
        seasonality: "all_season",
        occasions: %w[work_meeting date_night],
        base_impact: 80,
        matcher: ->(g) { g.category == "bottom" && %w[business formal smart_casual].include?(g.formality) },
        options: [
          {
            "brand" => "Aritzia",
            "name" => "The Effortless Pant",
            "price_cents" => 14800,
            "currency" => "USD",
            "color" => "navy",
            "gender" => "women",
            "styles" => %w[minimalist business modern],
            "url" => "https://www.aritzia.com/us/en/search?q=effortless+pant",
            "image_url" => "https://images.unsplash.com/photo-1594633312681-425c7b8d7718?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Lululemon",
            "name" => "ABC Classic-Fit Trouser",
            "price_cents" => 12800,
            "currency" => "USD",
            "color" => "navy",
            "gender" => "men",
            "styles" => %w[smart_casual business athleisure],
            "url" => "https://shop.lululemon.com/search?Ntt=abc+trouser",
            "image_url" => "https://images.unsplash.com/photo-1473966968600-fa801b869a1a?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Uniqlo",
            "name" => "Pleated Wide Trousers",
            "price_cents" => 4990,
            "currency" => "USD",
            "color" => "charcoal",
            "gender" => "unisex",
            "styles" => %w[minimalist smart_casual business],
            "url" => "https://www.uniqlo.com/us/en/search?q=pleated+trousers",
            "image_url" => "https://images.unsplash.com/photo-1509631179647-0177331693ae?auto=format&fit=crop&w=800&q=80"
          }
        ]
      },
      {
        gap_key: "merino_layer",
        title: "Fine-Knit Merino Crewneck",
        category: "top",
        sub_category: "sweater",
        color_primary: "grey",
        formality: "smart_casual",
        seasonality: "mild",
        occasions: %w[work_meeting casual date_night],
        base_impact: 76,
        matcher: ->(g) { g.category == "top" && %w[sweater knit cardigan turtleneck].include?(g.sub_category) },
        options: [
          {
            "brand" => "Uniqlo",
            "name" => "Extra Fine Merino Crew Neck Sweater",
            "price_cents" => 4990,
            "currency" => "USD",
            "color" => "grey",
            "gender" => "unisex",
            "styles" => %w[minimalist classic smart_casual],
            "url" => "https://www.uniqlo.com/us/en/search?q=merino+crew+neck",
            "image_url" => "https://images.unsplash.com/photo-1576566588028-4147f3842f27?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Quince",
            "name" => "100% Australian Merino Wool Crewneck",
            "price_cents" => 5990,
            "currency" => "USD",
            "color" => "charcoal",
            "gender" => "unisex",
            "styles" => %w[minimalist classic],
            "url" => "https://www.quince.com/search?q=merino+crewneck",
            "image_url" => "https://images.unsplash.com/photo-1620799140408-edc6dcb6d633?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "COS",
            "name" => "Regular-Fit Merino Knit",
            "price_cents" => 9900,
            "currency" => "USD",
            "color" => "navy",
            "gender" => "unisex",
            "styles" => %w[minimalist modern],
            "url" => "https://www.cos.com/en_usd/search.html?q=merino+sweater",
            "image_url" => "https://images.unsplash.com/photo-1434389677669-e08b4cac3105?auto=format&fit=crop&w=800&q=80"
          }
        ]
      },
      {
        gap_key: "everyday_accessory",
        title: "Minimalist Gold Hoops or Leather Belt",
        category: "accessory",
        sub_category: "jewelry",
        color_primary: "gold",
        formality: "smart_casual",
        seasonality: "all_season",
        occasions: %w[work_meeting date_night casual],
        base_impact: 72,
        matcher: ->(g) { g.category == "accessory" },
        options: [
          {
            "brand" => "Mejuri",
            "name" => "Chunky Medium Hoops",
            "price_cents" => 7800,
            "currency" => "USD",
            "color" => "gold",
            "gender" => "women",
            "styles" => %w[minimalist modern chic],
            "url" => "https://mejuri.com/search?q=hoops",
            "image_url" => "https://images.unsplash.com/photo-1535632066927-ab7c9ab60908?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Anderson's",
            "name" => "Classic Smooth Leather Dress Belt",
            "price_cents" => 11500,
            "currency" => "USD",
            "color" => "black",
            "gender" => "unisex",
            "styles" => %w[classic business smart_casual],
            "url" => "https://www.mrporter.com/en-us/search/andersons+belt",
            "image_url" => "https://images.unsplash.com/photo-1553062407-98eeb64c6a62?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Madewell",
            "name" => "Chunky Small Hoop Earrings",
            "price_cents" => 2800,
            "currency" => "USD",
            "color" => "gold",
            "gender" => "women",
            "styles" => %w[casual minimalist],
            "url" => "https://www.madewell.com/search?q=gold+hoops",
            "image_url" => "https://images.unsplash.com/photo-1611591437281-460bfbe1220a?auto=format&fit=crop&w=800&q=80"
          },
          {
            "brand" => "Timex",
            "name" => "Marlin Minimalist Leather Watch",
            "price_cents" => 15900,
            "currency" => "USD",
            "color" => "black",
            "gender" => "men",
            "styles" => %w[classic minimalist business],
            "url" => "https://timex.com/search?q=marlin",
            "image_url" => "https://images.unsplash.com/photo-1524592094714-0f0654e20314?auto=format&fit=crop&w=800&q=80"
          }
        ]
      }
    ].freeze

    def self.all
      ITEMS
    end

    def self.find(gap_key)
      ITEMS.find { |item| item[:gap_key] == gap_key.to_s }
    end
  end
end
