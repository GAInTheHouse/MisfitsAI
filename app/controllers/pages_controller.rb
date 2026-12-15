# frozen_string_literal: true

class PagesController < ApplicationController
  skip_before_action :authenticate_user!
  skip_before_action :require_onboarding!

  def privacy
  end

  def terms
  end
end
