# frozen_string_literal: true

require "rails_helper"

RSpec.describe "GET /admin/ai_usage", type: :request do
  let(:valid_key) { "test-analytics-key-123" }
  let(:headers) { { "X-Analytics-Key" => valid_key } }

  around do |example|
    ClimateControl.modify(ANALYTICS_INTERNAL_API_KEY: valid_key) { example.run }
  end

  it "groups today's calls by kind and ignores yesterday" do
    today = Time.current.utc.beginning_of_day + 3.hours
    create(:ai_call, kind: "garment_image", est_cost_cents: 4, latency_ms: 100, created_at: today)
    create(:ai_call, kind: "garment_image", est_cost_cents: 6, latency_ms: 300, created_at: today)
    create(:ai_call, kind: "outfit_explanation", est_cost_cents: 2, latency_ms: 50, created_at: today)
    create(:ai_call, kind: "garment_image", est_cost_cents: 99, latency_ms: 1, created_at: today - 2.days)

    get "/admin/ai_usage", headers: headers

    expect(response).to have_http_status(:ok)
    body = JSON.parse(response.body)
    expect(body["date"]).to eq(today.to_date.iso8601)
    by_kind = body["by_kind"].index_by { _1["kind"] }
    expect(by_kind.keys).to contain_exactly("garment_image", "outfit_explanation")
    expect(by_kind["garment_image"]).to include(
      "calls" => 2, "est_cost_cents" => 10.0, "avg_latency_ms" => 200.0
    )
    expect(by_kind["outfit_explanation"]).to include(
      "calls" => 1, "est_cost_cents" => 2.0, "avg_latency_ms" => 50.0
    )
  end

  it "returns an empty breakdown when nothing ran today" do
    get "/admin/ai_usage", headers: headers

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)["by_kind"]).to eq([])
  end
end
