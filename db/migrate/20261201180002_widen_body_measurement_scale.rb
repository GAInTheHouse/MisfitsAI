# frozen_string_literal: true

# Issue #57: two decimals so imperial values survive the round trip through cm/kg (165 lb is 74.84 kg; with one
# decimal it came back as 164.9 lb). Widening keeps every existing value.
class WidenBodyMeasurementScale < ActiveRecord::Migration[8.0]
  FIELDS = %i[height_cm weight_kg chest_cm waist_cm hips_cm inseam_cm].freeze

  def up
    FIELDS.each { change_column :body_measurements, _1, :decimal, precision: 5, scale: 2 }
  end

  def down
    FIELDS.each { change_column :body_measurements, _1, :decimal, precision: 5, scale: 1 }
  end
end
