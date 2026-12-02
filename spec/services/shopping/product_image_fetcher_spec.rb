# frozen_string_literal: true

require "rails_helper"

RSpec.describe Shopping::ProductImageFetcher do
around do |example|
  original_key = ENV["SERPER_API_KEY"]
  original_allow = ENV["ALLOW_SERPER_IN_TEST"]
  ENV["ALLOW_SERPER_IN_TEST"] = "true"
  example.run
ensure
  ENV["SERPER_API_KEY"] = original_key
  ENV["ALLOW_SERPER_IN_TEST"] = original_allow
end

  it "returns nil when SERPER_API_KEY is not set" do
    ENV["SERPER_API_KEY"] = nil
    expect(described_class.fetch(brand: "Uniqlo", name: "Tailored Blazer")).to be_nil
  end

  it "returns the first valid imageUrl from the Serper response" do
    ENV["SERPER_API_KEY"] = "test-key"
    response = instance_double(
      Net::HTTPOK,
      body: { shopping: [ { "imageUrl" => "https://cdn.example.com/blazer.jpg" } ] }.to_json
    )
    allow(response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(true)

    http = instance_double(Net::HTTP)
    allow(Net::HTTP).to receive(:new).and_return(http)
    allow(http).to receive(:use_ssl=)
    allow(http).to receive(:open_timeout=)
    allow(http).to receive(:read_timeout=)
    allow(http).to receive(:request).and_return(response)

    url = described_class.fetch(brand: "Uniqlo", name: "Tailored Blazer", color: "navy")
    expect(url).to eq("https://cdn.example.com/blazer.jpg")
  end

  it "returns nil gracefully on network errors" do
    ENV["SERPER_API_KEY"] = "test-key"
    allow(Net::HTTP).to receive(:new).and_raise(SocketError, "offline")

    expect(described_class.fetch(brand: "Uniqlo", name: "Tailored Blazer")).to be_nil
  end
end
