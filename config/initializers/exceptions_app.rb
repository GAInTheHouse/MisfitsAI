# frozen_string_literal: true

# Resolved on the first exception. Referencing the constant here would
# autoload it before the autoloader is ready.
Rails.application.config.exceptions_app = ->(env) { ExceptionsApp.call(env) }
