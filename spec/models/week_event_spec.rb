# frozen_string_literal: true

require "rails_helper"

RSpec.describe WeekEvent do
  it "names the weekday and treats a none day as casual" do
    event = build(:week_event, date: Date.new(2026, 12, 7), event_type: "none")

    expect(event.day_name).to eq("Monday")
    expect(event.effective_event_type).to eq("casual")

    event.event_type = "gym"
    expect(event.effective_event_type).to eq("gym")
  end
end
