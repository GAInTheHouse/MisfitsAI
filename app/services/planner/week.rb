# frozen_string_literal: true

module Planner
  module Week
    module_function

    def current_start(user)
      Time.current.in_time_zone(user.time_zone).to_date.beginning_of_week(:monday)
    end

    def range_label(week_start)
      return if week_start.blank?

      finish = week_start + 6
      if week_start.month == finish.month && week_start.year == finish.year
        "#{week_start.strftime("%B %-d")}\u2013#{finish.day}"
      else
        "#{week_start.strftime("%B %-d")}\u2013#{finish.strftime("%B %-d")}"
      end
    end

    # Pending rows with no sentence yet are still streaming. A failed explanation counts as finished.
    def intro_sentence(week_plan)
      range = range_label(week_plan&.week_start)
      if week_plan.nil? || week_plan.explanations_still_streaming?
        return "We're putting together 7 looks for you. Explanations stream in as they're ready." if range.nil?

        "We're putting together 7 looks for #{range}. Explanations stream in as they're ready."
      elsif range
        "Your looks for #{range} are ready."
      else
        "Your looks are ready."
      end
    end
  end
end
