# frozen_string_literal: true

require "rails_helper"

RSpec.describe Planner::ExplainOutfitJob, type: :job do
  let(:user) { create(:user) }
  let(:plan) { create(:week_plan, user:) }
  let(:top) { create(:garment, :top, user:) }
  let!(:rec) do
    create(:outfit_recommendation, week_plan: plan, top:, event_type: "work_meeting", explanation_status: "pending")
  end

  it "writes AI explanation and marks ready" do
    described_class.perform_now(rec.id)
    rec.reload
    expect(rec.explanation).to be_present
    expect(rec.explanation_status).to eq("ready")
  end

  it "uses template when grounded and text fail" do
    Ai::Client::Fake.stub("outfit_explanation", Ai::TransientError.new("down"))

    described_class.perform_now(rec.id)
    rec.reload
    expect(rec.explanation).to include("best available pieces")
    expect(rec.explanation_status).to eq("failed")
  end

  it "broadcasts a timeline marker only when the day has more than one outfit" do
    captured = []
    allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to) do |*, **kwargs|
      captured << kwargs
    end

    described_class.perform_now(rec.id)
    single = captured.find { _1[:partial] == "today_outfits/segment" }
    expect(single[:locals][:marker]).to be(false)
    single_html = ApplicationController.render(partial: "today_outfits/segment", locals: single[:locals])
    expect(single_html).to include("timeline-segment")
    expect(single_html).not_to include("-left-[7px]")

    create(:outfit_recommendation, week_plan: plan, date: rec.date, segment_index: 1, top:)
    captured.clear
    described_class.perform_now(rec.id)
    several = captured.find { _1[:partial] == "today_outfits/segment" }
    expect(several[:locals][:marker]).to be(true)
    several_html = ApplicationController.render(partial: "today_outfits/segment", locals: several[:locals])
    expect(several_html).to include("-left-[7px]")
  end

  it "text fallback receives plain strings, not raw Hash objects" do
    allow_any_instance_of(Ai::Client::Fake).to receive(:grounded_text).and_raise(Ai::TransientError.new("down"))

    described_class.perform_now(rec.id)

    text_call = Ai::Client::Fake.calls.find { _1[:method] == :generate_text }
    expect(text_call).not_to be_nil
    expect(text_call[:prompt]).not_to match(/\{:?["']?text["']?=>/)
    expect(rec.reload.explanation_status).to eq("ready")
  end

  it "does not ask the stylist to praise a look with no top or bottom" do
    jacket = create(:garment, :outerwear, user:, name: "Nehru Jacket")
    bare = create(:outfit_recommendation, week_plan: plan, outerwear: jacket, top: nil, bottom: nil, dress: nil,
                  event_type: "work_meeting", date: plan.week_start + 1, segment_index: 1,
                  explanation_status: "pending", explanation: nil)

    described_class.perform_now(bare.id)

    expect(Ai::Client::Fake.calls.map { _1[:method] }).not_to include(:grounded_text, :generate_text)
    expect(bare.reload.explanation).to be_blank
    expect(bare.explanation_status).to eq("ready")
  end

  %w[mismatched uncomfortable wrong incomplete].each do |word|
    it "stores the template sentence when the model says the outfit is #{word}" do
      bottom = create(:garment, :bottom, user:)
      rec.update!(bottom:)
      Ai::Client::Fake.stub("outfit_explanation", "This outfit feels #{word} for the day.")

      described_class.perform_now(rec.id)

      expect(rec.reload.explanation).to include("best available pieces")
      expect(rec.explanation).not_to include(word)
      expect(rec.explanation_status).to eq("ready")
    end
  end

  it "asks the stylist not to criticize a complete outfit" do
    expect(Planner::Prompts::EXPLANATION_SYSTEM).to include(
      "Never describe the outfit as mismatched, uncomfortable, wrong, or incomplete."
    )
  end

  it "replaces the onboarding intro once the last explanation is saved" do
    create(:outfit_recommendation, week_plan: plan, date: plan.week_start + 1, segment_index: 1,
           event_type: "casual", explanation: "A clean casual look.", explanation_status: "ready")

    streams = turbo_stream_broadcasts_to([ user, :planner ]) { described_class.perform_now(rec.id) }

    intro = streams.find { _1["target"] == "onboarding_week_intro" }
    html = intro.at("template").inner_html
    expect(html).to include("are ready")
    expect(html).not_to include("Explanations stream in")
  end

  it "leaves the streaming intro in place while another explanation is still pending" do
    create(:outfit_recommendation, week_plan: plan, date: plan.week_start + 1, segment_index: 1,
           event_type: "gym", explanation_status: "pending", explanation: nil)

    streams = turbo_stream_broadcasts_to([ user, :planner ]) { described_class.perform_now(rec.id) }

    expect(streams.find { _1["target"] == "onboarding_week_intro" }).to be_nil
  end
end
