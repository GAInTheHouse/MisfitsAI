# frozen_string_literal: true

# Saved photos of the user's face (issue #88). Available during onboarding, because the closet step needs
# them before onboarding is finished.
class FaceReferencesController < ApplicationController
  skip_before_action :require_onboarding!

  def create
    result = Profiles::FaceReferences.add(current_user.profile, params[:photos])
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
end
