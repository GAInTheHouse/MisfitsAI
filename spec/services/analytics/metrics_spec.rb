# frozen_string_literal: true

require "rails_helper"
require "google/analytics/data/v1beta"

RSpec.describe Analytics::Metrics do
  before { Rails.cache.clear }

  def blank_env
    {
      "GA4_PROPERTY_ID" => "",
      "GOOGLE_SERVICE_ACCOUNT_JSON" => "",
      "FORMSPREE_FORM_ID" => "",
      "FORMSPREE_API_KEY" => "",
      "WAITLIST_SHEET_CSV_URL" => "",
      "WAITLIST_CSV_SKIP_HEADER" => "true"
    }
  end

  def with_metrics(**env)
    ClimateControl.modify(blank_env.merge(env.transform_keys(&:to_s))) { yield }
  end

  def stub_ga4(rows:)
    response = double("GA4 report", rows:)
    client = instance_double(Google::Analytics::Data::V1beta::AnalyticsData::Client, run_report: response)
    allow(Google::Analytics::Data::V1beta::AnalyticsData::Client).to receive(:new) do |&block|
      config = double("ga4 config")
      allow(config).to receive(:credentials=)
      block.call(config)
      client
    end
    client
  end

  def ga4_env
    { GA4_PROPERTY_ID: "properties/1", GOOGLE_SERVICE_ACCOUNT_JSON: '{"type":"service_account"}' }
  end

  it "reads active users and page views from GA4" do
    row = double("row", metric_values: [ { value: "12" }, { value: "40" } ])
    client = stub_ga4(rows: [ row ])

    result = with_metrics(**ga4_env) { described_class.call(period_days: 28) }

    expect(client).to have_received(:run_report)
    expect(result).to include(active_users: 12, page_views: 40, ga4_configured: true)
  end

  it "reports GA4 as unconfigured when the client fails" do
    client = instance_double(Google::Analytics::Data::V1beta::AnalyticsData::Client)
    allow(client).to receive(:run_report).and_raise(StandardError, "unavailable")
    allow(Google::Analytics::Data::V1beta::AnalyticsData::Client).to receive(:new).and_return(client)

    result = with_metrics(**ga4_env) { described_class.ga4_report }

    expect(result).to eq(active_users: 0, page_views: 0, configured: false)
  end

  it "prefers the Formspree total over the sheet and the local waitlist" do
    WaitlistEntry.create!(email: "local@example.com")
    stub_request(:get, "https://formspree.io/api/0/forms/form-1/submissions")
      .with(basic_auth: [ "", "secret" ])
      .to_return(status: 200, body: { total: 9 }.to_json)
    stub_request(:get, "https://example.com/waitlist.csv").to_return(status: 200, body: "email\na@b.com\n")

    result = with_metrics(
      FORMSPREE_FORM_ID: "form-1", FORMSPREE_API_KEY: "secret",
      WAITLIST_SHEET_CSV_URL: "https://example.com/waitlist.csv"
    ) { described_class.call(period_days: 7) }

    expect(result[:waitlist]).to eq(9)
  end

  it "counts Formspree submissions when the payload has no total" do
    stub_request(:get, "https://formspree.io/api/0/forms/form-1/submissions")
      .to_return(status: 200, body: { submissions: [ { email: "a@b.com" }, { email: "c@d.com" } ] }.to_json)

    result = with_metrics(FORMSPREE_FORM_ID: "form-1", FORMSPREE_API_KEY: "secret") do
      described_class.call(period_days: 7)
    end

    expect(result[:waitlist]).to eq(2)
  end

  it "uses the sheet when Formspree times out, and can keep the header row" do
    stub_request(:get, %r{formspree.io}).to_timeout
    stub_request(:get, "https://example.com/waitlist.csv").to_return(status: 200, body: "email\na@b.com\nb@c.com\n")

    skipped = with_metrics(
      FORMSPREE_FORM_ID: "form-1", FORMSPREE_API_KEY: "secret",
      WAITLIST_SHEET_CSV_URL: "https://example.com/waitlist.csv"
    ) { described_class.call(period_days: 7) }
    expect(skipped[:waitlist]).to eq(2)

    Rails.cache.clear
    kept = with_metrics(
      WAITLIST_SHEET_CSV_URL: "https://example.com/waitlist.csv",
      WAITLIST_CSV_SKIP_HEADER: "false"
    ) { described_class.call(period_days: 8) }
    expect(kept[:waitlist]).to eq(3)
  end

  it "falls back to local waitlist rows when the sheet fails" do
    WaitlistEntry.create!(email: "local@example.com")
    stub_request(:get, "https://example.com/missing.csv").to_return(status: 404, body: "")
    stub_request(:get, "https://example.com/down.csv").to_raise(SocketError)

    missing = with_metrics(WAITLIST_SHEET_CSV_URL: "https://example.com/missing.csv") do
      described_class.call(period_days: 7)
    end
    raised = with_metrics(WAITLIST_SHEET_CSV_URL: "https://example.com/down.csv") do
      described_class.call(period_days: 8)
    end

    expect(missing[:waitlist]).to eq(1)
    expect(raised[:waitlist]).to eq(1)
  end

  it "counts local waitlist rows when no remote source is configured" do
    WaitlistEntry.create!(email: "local@example.com")

    result = with_metrics { described_class.call(period_days: 7) }

    expect(result[:waitlist]).to eq(1)
    expect(result[:ga4_configured]).to be false
  end
end
