# frozen_string_literal: true

# HTML 404s render inside the application layout. Every other status and
# format stays on ActionDispatch::PublicExceptions (public/422.html,
# public/500.html, and the JSON body). A failure here falls back to those
# static files instead of ShowExceptions' plain-text administrator page.
class ExceptionsApp
  def self.call(env)
    request = ActionDispatch::Request.new(env)
    return public_exceptions.call(env) unless html_not_found?(request)

    ErrorsController.action(:not_found).call(env)
  rescue StandardError => error
    Rails.logger.error("Friendly 404 failed: #{error.class}: #{error.message}")
    public_exceptions.call(env)
  end

  def self.html_not_found?(request)
    request.path_info.delete_prefix("/").to_i == 404 && request.format.html?
  end

  def self.public_exceptions
    ActionDispatch::PublicExceptions.new(Rails.public_path)
  end

  private_class_method :html_not_found?, :public_exceptions
end
