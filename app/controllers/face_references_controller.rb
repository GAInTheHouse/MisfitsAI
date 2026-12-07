# frozen_string_literal: true

# Saved photos of the user's face (issue #88). Available during onboarding, because the closet step needs
# them before onboarding is finished.
class FaceReferencesController < ApplicationController
  skip_before_action :require_onboarding!

  def create
    profile = current_user.profile
    result = Profiles::FaceReferences.add(profile, params[:photos])
    enqueue_portrait(profile) if result.added.positive?
    if result.added.positive?
      redirect_back fallback_location: profile_path, notice: result.notice
    else
      redirect_back fallback_location: profile_path, alert: result.error
    end
  end

  def destroy
    Profiles::FaceReferences.remove!(current_user.profile, params[:id])
    redirect_back fallback_location: profile_path, notice: "Removed that photo."
  end

  private

  # The first save, a retry after failure, and a save after a finished portrait start a drawing.
  # A save while one is already running leaves that job to finish.
  def enqueue_portrait(profile)
    return unless Feature.enabled?(:avatar)
    return if profile.avatar_status == "pending"

    Avatars::SelfieUpload.enqueue_saved!(profile)
  end
end
