# frozen_string_literal: true

class ProfilesController < ApplicationController
  skip_before_action :require_onboarding!

  SECTIONS = %w[personal style sizes avatar_prefs].freeze

  def show
    @profile = current_user.profile
    @measurement_form = Profiles::MeasurementForm.new(measurement: current_user.body_measurement || BodyMeasurement.new)
  end

  def update
    @profile = current_user.profile
    section  = params[:section].to_s

    if SECTIONS.include?(section)
      update_profile_section(section)
    else
      redirect_to profile_path, alert: "Unknown section."
    end
  end

  private

  # Sections live in turbo frames (profiles/show). Update the frame's contents rather than replace the frame:
  # a replace drops the frame, so a second save in the same visit had nothing left to update.
  def update_profile_section(section)
    permitted = permitted_params_for(section)
    if @profile.update(permitted)
      respond_to do |format|
        format.turbo_stream do
          flash.now[:notice] = "Saved"
          render turbo_stream: [
            turbo_stream.update("profile_#{section}", partial: "profiles/#{section}", locals: { profile: @profile }),
            turbo_stream.update("flash", partial: "shared/flash")
          ]
        end
        format.html { redirect_to profile_path, notice: "Saved" }
      end
    else
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("profile_#{section}", partial: "profiles/#{section}", locals: { profile: @profile })
        end
        format.html { render :show, status: :unprocessable_entity }
      end
    end
  end

  def permitted_params_for(section)
    case section
    when "personal"
      params.require(:user_profile).permit(:gender, :birthday)
    when "style"
      # Unchecked boxes omit the array, which would leave the previous aesthetics, palette, or brands in place.
      permitted = params.require(:user_profile).permit(
        :skin_tone, :color_tone,
        favorite_colors: [], avoided_colors: [],
        aesthetics: [], style_color_tones: [], brands: []
      )
      %i[aesthetics style_color_tones brands].each { |key| permitted[key] = [] unless permitted.key?(key) }
      permitted
    when "sizes"
      params.require(:user_profile).permit(:top_size, :bottom_size, :shoe_size, :shoe_size_system)
    when "avatar_prefs"
      params.require(:user_profile).permit(:hair_style, :hair_color, :body_type)
    else
      {}
    end
  end
end
