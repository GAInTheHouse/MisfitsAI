# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Week plan day rows (issue #131)", type: :request do
  let(:user) { create(:user, :onboarded, time_zone: "America/New_York") }
  let(:plan) { Planner::WeekPlanner.ensure_week!(user:) }
  let(:event_types) { %w[work_meeting date_night gym casual none] }

  before { sign_in user }

  def add_two_events(event)
    zone = ActiveSupport::TimeZone[user.time_zone]
    create(:calendar_event, week_event: event, summary: "Spin class", position: 0,
                            starts_at: zone.parse("#{event.date} 07:00"))
    create(:calendar_event, week_event: event, summary: "Client pitch", position: 1,
                            starts_at: zone.parse("#{event.date} 10:00"))
  end

  describe "GET /week_plan" do
    it "names each day's choices with the weekday and date and gives every radio its own id" do
      events = plan.week_events.order(:date).to_a
      expect(events.map { |event| event.date.strftime("%A") }).to eq(
        %w[Monday Tuesday Wednesday Thursday Friday Saturday Sunday]
      )

      get week_plan_path

      expect(response).to have_http_status(:ok)
      html = Nokogiri::HTML(response.body)
      rows = html.css(".week-plan-row")
      expect(rows.size).to eq(7)
      expect(html.at_css("style").text).to include("@keyframes weekRowIn")

      rows.zip(events).each do |row, event|
        weekday = event.date.strftime("%A")
        date_text = event.date.strftime("%b %-d")
        fieldset = row.at_css("fieldset")
        frame_id = row.parent["id"]

        expect(row.at_css(".font-medium").text.strip).to eq(weekday)
        expect(row.at_css(".text-sm").text.strip).to eq(date_text)
        expect(row.css("fieldset").size).to eq(1)
        expect(fieldset["class"]).to eq("border-0 p-0 m-0 min-w-0")
        expect(fieldset.at_css("legend").text.squish).to eq("#{weekday}, #{date_text}")
        expect(fieldset.at_css("legend span")["class"]).to include("sr-only")
        expect(row["style"]).to include("weekRowIn")

        event_types.each do |value|
          input = fieldset.at_css(%(input[type="radio"][value="#{value}"]))
          expect(input["id"]).to eq("#{frame_id}_week_event_event_type_#{value}")
          expect(input["name"]).to eq("week_event[event_type]")
          expect(input["aria-label"]).to be_nil
        end
      end

      ids = html.css('.week-plan-row input[type="radio"]').map { |input| input["id"] }
      expect(ids.size).to eq(35)
      expect(ids.uniq.size).to eq(35)
    end

    it "lists both timed events on a day" do
      event = plan.week_events.order(:date).second
      add_two_events(event)

      get week_plan_path

      row = Nokogiri::HTML(response.body).css(".week-plan-row").find { |candidate|
        candidate.at_css(".font-medium").text.strip == event.date.strftime("%A")
      }
      expect(row.text).to include("Spin class")
      expect(row.text).to include("Client pitch")
    end
  end

  describe "PATCH /week_plan/events/:id" do
    let(:event) { plan.week_events.order(:date).second }

    it "morphs the day in place without replaying the entrance animation" do
      plan.update!(source: "google")
      add_two_events(event)

      patch week_plan_event_path(event),
            params: { week_event: { event_type: "date_night" } },
            as: :turbo_stream

      expect(response).to have_http_status(:ok)
      stream = Nokogiri::HTML(response.body).at_css("turbo-stream")
      expect(stream["action"]).to eq("replace")
      expect(stream["method"]).to eq("morph")
      expect(stream["target"]).to eq(ActionView::RecordIdentifier.dom_id(event))
      expect(response.body).to include(event.date.strftime("%A, %b %-d"))
      expect(response.body).not_to include("weekRowIn")
      expect(response.body).not_to include("Spin class")
      expect(response.body).not_to include("Client pitch")
      checked = Nokogiri::HTML(response.body).at_css('input[type="radio"][checked]')
      expect(checked["value"]).to eq("date_night")

      event.reload
      expect(event.event_type).to eq("date_night")
      expect(event.calendar_events).to be_empty
      expect(plan.reload.source).to eq("manual")
    end

    it "redirects an HTML update to the week plan" do
      patch week_plan_event_path(event), params: { week_event: { event_type: "gym" } }

      expect(response).to redirect_to(week_plan_path)
      expect(event.reload.event_type).to eq("gym")
      expect(plan.reload.source).to eq("manual")
    end
  end
end
