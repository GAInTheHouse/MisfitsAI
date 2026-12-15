# frozen_string_literal: true

require "rails_helper"

RSpec.describe Wardrobe::Search::ResultIdentity do
  def row(title: "White shirt", link: "https://shop.example.com/p")
    { "title" => title, "link" => link }
  end

  describe ".product_key" do
    it "ignores scheme, www, a trailing slash, the fragment, and tracking params" do
      bare = described_class.product_key(row(link: "https://shop.example.com/item?color=navy&sku=1"))
      decorated = described_class.product_key(row(
        link: "http://WWW.shop.example.com/item/?utm_source=google&gclid=abc&fbclid=f&srsltid=s&ved=v&gws_rd=g&color=navy&sku=1#photo"
      ))

      expect(bare).to eq("shop.example.com/item?color=navy&sku=1")
      expect(decorated).to eq(bare)
    end

    it "keeps products apart when sku or color differs" do
      navy = described_class.product_key(row(link: "https://shop.example.com/item?sku=1&color=navy"))
      other = described_class.product_key(row(link: "https://shop.example.com/item?color=white&sku=1"))

      expect(other).not_to eq(navy)
    end

    it "has no key for a missing or invalid link" do
      expect(described_class.product_key(row(link: nil))).to be_nil
      expect(described_class.product_key(row(link: ""))).to be_nil
      expect(described_class.product_key("title" => "Shirt")).to be_nil
      expect(described_class.product_key(row(link: "not a url"))).to be_nil
      expect(described_class.product_key(row(link: "javascript:alert(1)"))).to be_nil
      expect(described_class.product_key(row(link: "https://shop.example.com/p?sku=%ZZ"))).to be_nil
      expect(described_class.product_key(row(link: "http://exa mple.com/p"))).to be_nil
    end
  end

  describe ".seo_key" do
    let(:zalora) { "Buy COS COTTON OXFORD SHIRT 2026 Online | ZALORA Philippines" }

    it "matches a squished SEO title on the same host, ignoring case and www" do
      left = described_class.seo_key(row(title: zalora, link: "https://www.zalora.com.ph/a"))
      right = described_class.seo_key(row(title: "  #{zalora.downcase}  ", link: "https://zalora.com.ph/b"))

      expect(left).to eq("zalora.com.ph\n#{zalora.downcase}")
      expect(right).to eq(left)
    end

    it "matches a long title that has none of the other SEO markers" do
      title = "Cotton oxford shirt #{'x' * 40}"
      expect(title.length).to be >= described_class::SEO_TITLE_LENGTH
      expect(described_class.seo_key(row(title: title, link: "https://www.shop.example.com/a")))
        .to eq(described_class.seo_key(row(title: title, link: "https://shop.example.com/b")))
    end

    it "has no key for a short plain title, a different host, or a missing link" do
      expect(described_class.seo_key(row(title: "White shirt", link: "https://shop.example.com/a"))).to be_nil
      expect(described_class.seo_key(row(title: "Cotton oxford shirt", link: "https://shop.example.com/a"))).to be_nil
      expect(described_class.seo_key(row(title: zalora, link: "https://other.example.com/a")))
        .not_to eq(described_class.seo_key(row(title: zalora, link: "https://zalora.com.ph/a")))
      expect(described_class.seo_key(row(title: zalora, link: ""))).to be_nil
    end
  end
end
