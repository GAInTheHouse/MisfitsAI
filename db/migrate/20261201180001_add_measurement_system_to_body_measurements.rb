# frozen_string_literal: true

# Issue #57: the unit system the user enters and reads measurements in. Values stay stored in cm/kg.
class AddMeasurementSystemToBodyMeasurements < ActiveRecord::Migration[8.0]
  def change
    add_column :body_measurements, :measurement_system, :string, null: false, default: "metric"
  end
end
