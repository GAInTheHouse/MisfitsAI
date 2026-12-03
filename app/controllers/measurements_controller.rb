# frozen_string_literal: true

class MeasurementsController < ApplicationController
  skip_before_action :require_onboarding!

  def update
    measurement = current_user.body_measurement || current_user.build_body_measurement
    # Issue #57: values arrive in the chosen unit system and are stored in cm/kg.
    @form = Profiles::MeasurementForm.new(measurement:, params: measurement_params)
    if @form.save
      respond_to do |format|
        format.turbo_stream do
          flash.now[:notice] = "Saved"
          render turbo_stream: [
            turbo_stream.update("profile_measurements", partial: "profiles/measurements",
                                 locals: { form: Profiles::MeasurementForm.new(measurement: @form.measurement) }),
            turbo_stream.update("flash", partial: "shared/flash")
          ]
        end
        format.html { redirect_to profile_path, notice: "Saved" }
      end
    else
      respond_to do |format|
        format.turbo_stream do
          render turbo_stream: turbo_stream.update("profile_measurements", partial: "profiles/measurements",
                                                    locals: { form: @form })
        end
        format.html do
          @profile = current_user.profile
          @measurement_form = @form
          render "profiles/show", status: :unprocessable_entity
        end
      end
    end
  end

  private

  def measurement_params
    params.require(:body_measurement).permit(:measurement_system, *Profiles::MeasurementForm::INPUT_FIELDS.values.flatten)
  end
end
