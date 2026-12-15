# frozen_string_literal: true

class ApplicationController < ActionController::Base
  allow_browser versions: :modern unless Rails.env.test?

  before_action :authenticate_user!
  before_action :require_onboarding!

  rescue_from ApplicationError, with: :handle_application_error
  rescue_from ActiveRecord::RecordNotFound, with: :handle_not_found

  helper_method :current_nav

  def current_nav
    @current_nav ||= begin
      path = request.path
      return :wardrobe if path.start_with?("/wardrobe", "/garments")
      return :shop if path == "/shop" || path.start_with?("/shop/")
      return :calendar if path.start_with?("/week_plan", "/calendar_sync")
      return :outfits if path.start_with?("/outfits", "/outfit_previews", "/weather")
      return :profile if path.start_with?("/profile", "/measurements", "/avatar", "/face_references", "/users")

      nil
    end
  end

  protected

  def after_sign_in_path_for(resource)
    if Feature.enabled?(:onboarding) && resource.onboarding_completed_at.nil?
      onboarding_path
    else
      wardrobe_path
    end
  end

  def require_onboarding!
    return unless Feature.enabled?(:onboarding)
    return if devise_controller?
    return if is_a?(PagesController)
    return if is_a?(Admin::BaseController)
    return if is_a?(Api::BaseController)
    return if controller_path.start_with?("onboarding/")
    return if controller_path.in?(%w[
      profiles measurements avatars outfit_previews face_references
      wardrobe/photo_libraries wardrobe/photo_intakes wardrobe/drafts
      wardrobe/intake_batches wardrobe/receipts wardrobe/searches
      garments
    ])
    return unless current_user
    return if current_user.onboarding_completed_at.present?

    deny_incomplete_onboarding
  end

  def handle_application_error(error)
    flash.now[:alert] = error.user_message
    respond_to do |format|
      format.html { redirect_back(fallback_location: root_path, alert: error.user_message) }
      # update, not replace: shared/flash has no #flash wrapper, so replace would remove the container.
      format.turbo_stream { render turbo_stream: turbo_stream.update("flash", partial: "shared/flash") }
      format.json { render json: { error: error.user_message }, status: :unprocessable_entity }
    end
  end

  def handle_not_found(_error)
    respond_to do |format|
      format.html { render template: "errors/not_found", status: :not_found, layout: "application" }
      format.json { head :not_found }
      format.any { head :not_found }
    end
  end

  private

  # GET and HEAD stay on the requested URL. Other browser verbs redirect back so a
  # Turbo form post does not paint this page over the screen the user was on.
  def deny_incomplete_onboarding
    message = onboarding_lock_message
    if request.get? || request.head?
      render_onboarding_lock(message)
    elsif browser_onboarding_format?
      redirect_back fallback_location: wardrobe_path, alert: message
    else
      forbid_onboarding_lock(message)
    end
  end

  def render_onboarding_lock(message)
    if request.format.html?
      @onboarding_lock_message = message
      @onboarding_lock_section = onboarding_lock_section
      render "shared/onboarding_locked", status: :ok
    else
      forbid_onboarding_lock(message)
    end
  end

  def forbid_onboarding_lock(message)
    if request.format.json?
      render json: { error: message }, status: :forbidden
    else
      render plain: message, status: :forbidden
    end
  end

  def browser_onboarding_format?
    request.format.html? || request.format.turbo_stream?
  end

  def onboarding_lock_message
    lead = current_user.onboarding_step >= 5 ? "Finish your first week" : "Finish setup"
    "#{lead} to open #{onboarding_lock_section}."
  end

  def onboarding_lock_section
    path = request.path
    return "Shop" if path.start_with?("/shop")
    return "Calendar" if path.start_with?("/week_plan", "/calendar_sync")
    return "Outfits" if path.start_with?("/outfits", "/weather")
    return "Laundry" if laundry_destination?(path)

    "this page"
  end

  def laundry_destination?(path)
    path.start_with?("/wear_history") || path.end_with?("/laundry") || path == wash_all_wardrobe_path
  end
end
