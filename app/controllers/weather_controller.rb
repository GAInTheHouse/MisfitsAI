# frozen_string_literal: true

class WeatherController < ApplicationController
  before_action :authenticate_user!

  def show
    location = params[:location].to_s.strip.presence || Planner::Weather.location_for(current_user)
    @forecast = Planner::Weather.forecast_for(location: location, date: parsed_date)

    respond_to do |format|
      format.html
      format.json { render json: @forecast }
    end
  end

  private

  def parsed_date
    Date.iso8601(params[:date].to_s)
  rescue Date::Error
    Date.current
  end
end
