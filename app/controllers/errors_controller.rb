# frozen_string_literal: true

# HTML 404s from the exceptions app. Not routed: ShowExceptions calls the
# action with the original env, so a missing path cannot raise RoutingError again.
class ErrorsController < ApplicationController
  skip_before_action :authenticate_user!
  skip_before_action :require_onboarding!

  def not_found
    render template: "errors/not_found", status: :not_found, layout: "application"
  end
end
