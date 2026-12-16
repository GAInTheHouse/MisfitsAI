# frozen_string_literal: true

# One day of outfits. The current Monday–Sunday week, plus the previous Sunday
# so Monday can step back one day without opening the rest of that week.
class TodayOutfitsController < ApplicationController
  before_action :authenticate_user!

  def show
    @forecast = Planner::Weather.current_for(current_user)
    today = Time.current.in_time_zone(current_user.time_zone).to_date
    current_start = today.beginning_of_week(:monday)
    @date = selected_date(current_start) || today
    @week_plan = week_plan_for(@date, current_start)
    @previous_date = date_in_window(@date - 1, current_start)
    @next_date = date_in_window(@date + 1, current_start)
    @day_event = @week_plan&.week_events&.find_by(date: @date)
    @outfits = outfits_on(@date)
  end

  private

  def selected_date(current_start)
    date = Date.iso8601(params[:date].to_s)
    date_in_window(date, current_start)
  rescue Date::Error
    nil
  end

  # Current week, or the Sunday immediately before it. Older dates are rejected.
  def date_in_window(date, current_start)
    return unless date

    week = current_start..(current_start + 6)
    date if week.cover?(date) || date == current_start - 1
  end

  def week_plan_for(date, current_start)
    start = date.beginning_of_week(:monday)
    if start == current_start
      Planner::WeekPlanner.ensure_week!(user: current_user)
    else
      current_user.week_plans.find_by(week_start: start)
    end
  end

  def outfits_on(date)
    return OutfitRecommendation.none unless @week_plan

    @week_plan.outfit_recommendations.where(date:).in_day_order
              .includes(top: { image_attachment: :blob }, bottom: { image_attachment: :blob },
                        dress: { image_attachment: :blob }, outerwear: { image_attachment: :blob },
                        shoes: { image_attachment: :blob })
  end
end
