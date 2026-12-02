# frozen_string_literal: true

module Profiles
  # Issue #57: body measurements in the unit system the user picks. Storage stays in cm/kg (BodyMeasurement), so
  # Profiles::Context, the planner and avatar prompts are unchanged; this converts on the way in and out.
  #
  #   form = MeasurementForm.new(measurement:)                    # display values in the measurement's system
  #   form = MeasurementForm.new(measurement:, params: { ... })   # submitted values, in params[:measurement_system]
  #   form.save                                                   # converts, checks ranges, saves the measurement
  class MeasurementForm
    include ActiveModel::Model

    CM_PER_INCH = BigDecimal("2.54")
    KG_PER_POUND = BigDecimal("0.45359237")
    BODY_FIELDS = %i[chest waist hips inseam].freeze

    # Realistic ranges, in metric. Errors quote them in the user's own unit.
    RANGES = {
      height_cm: 50..250, weight_kg: 20..300, chest_cm: 40..200, waist_cm: 40..200, hips_cm: 40..200, inseam_cm: 30..120
    }.freeze

    LABELS = {
      height_cm: "Height", weight_kg: "Weight", chest_cm: "Chest / Bust", waist_cm: "Waist", hips_cm: "Hips",
      inseam_cm: "Inseam"
    }.freeze

    INPUT_FIELDS = {
      "metric" => %w[height_cm weight_kg chest_cm waist_cm hips_cm inseam_cm],
      "imperial" => %w[height_ft height_in weight_lb chest_in waist_in hips_in inseam_in]
    }.freeze

    attr_reader :measurement, :system

    def initialize(measurement:, params: nil)
      super()
      @measurement = measurement
      @params = params&.to_h&.stringify_keys
      submitted = @params&.dig("measurement_system")
      @system = BodyMeasurement::MEASUREMENT_SYSTEMS.include?(submitted) ? submitted : measurement.measurement_system
    end

    # Display values for one system. The page renders both, so it can switch without a round trip. After a failed
    # save, the submitted system shows exactly what the user typed.
    def values(for_system)
      return INPUT_FIELDS[for_system].index_with { @params[_1].to_s } if @params && for_system == system

      for_system == "imperial" ? imperial_values : metric_values
    end

    def save
      metric = system == "imperial" ? from_imperial : from_metric
      return false if errors.any?

      measurement.assign_attributes(metric.merge(measurement_system: system))
      return true if measurement.save

      measurement.errors.full_messages.each { errors.add(:base, _1) }
      false
    end

    # Plain numbers for inputs: 70.0 -> "70", 164.94 -> "164.9".
    def self.format(number)
      return "" if number.nil?

      rounded = number.to_f.round(1)
      rounded == rounded.to_i ? rounded.to_i.to_s : rounded.to_s
    end

    private

    def metric_values
      BodyMeasurement::MEASUREMENT_FIELDS.to_h { [ _1.to_s, self.class.format(measurement.public_send(_1)) ] }
    end

    def imperial_values
      feet, inches = feet_and_inches(measurement.height_cm)
      values = { "height_ft" => feet, "height_in" => inches,
                 "weight_lb" => self.class.format(measurement.weight_kg && measurement.weight_kg / KG_PER_POUND) }
      BODY_FIELDS.each do |f|
        cm = measurement.public_send(:"#{f}_cm")
        values["#{f}_in"] = self.class.format(cm && cm / CM_PER_INCH)
      end
      values
    end

    def feet_and_inches(cm)
      return [ "", "" ] if cm.nil?

      total = (cm / CM_PER_INCH).round(1)
      feet = (total / 12).floor
      [ feet.to_s, self.class.format(total - (feet * 12)) ]
    end

    def from_metric
      BodyMeasurement::MEASUREMENT_FIELDS.index_with do |field|
        number(field.to_s, LABELS.fetch(field)).tap { |value| check_range(field, value) if value }
      end
    end

    def from_imperial
      feet = number("height_ft", "Height (ft)")
      inches = number("height_in", "Height (in)")
      pounds = number("weight_lb", "Weight")
      result = {
        height_cm: feet.nil? && inches.nil? ? nil : (((feet || 0) * 12) + (inches || 0)) * CM_PER_INCH,
        weight_kg: pounds && pounds * KG_PER_POUND
      }
      BODY_FIELDS.each do |f|
        value = number("#{f}_in", LABELS.fetch(:"#{f}_cm"))
        result[:"#{f}_cm"] = value && value * CM_PER_INCH
      end

      result.each { |field, metric| check_range(field, metric) if metric }
      result.transform_values { _1&.round(2) }
    end

    def number(key, label)
      raw = @params&.dig(key).to_s.strip
      return nil if raw.empty?

      value = BigDecimal(raw)
      errors.add(:base, "#{label} can't be negative") if value.negative?
      value
    rescue ArgumentError
      errors.add(:base, "#{label} must be a number")
      nil
    end

    def check_range(field, metric)
      range = RANGES.fetch(field)
      return if range.cover?(metric)

      errors.add(:base, "#{LABELS.fetch(field)} must be between #{range_in_unit(field, range)}")
    end

    def range_in_unit(field, range)
      if system == "metric"
        "#{range.min} and #{range.max} #{field == :weight_kg ? 'kg' : 'cm'}"
      elsif field == :height_cm
        "#{feet_inches_text(range.min)} and #{feet_inches_text(range.max)}"
      elsif field == :weight_kg
        "#{(range.min / KG_PER_POUND).round} and #{(range.max / KG_PER_POUND).round} lb"
      else
        "#{(range.min / CM_PER_INCH).round} and #{(range.max / CM_PER_INCH).round} in"
      end
    end

    def feet_inches_text(cm)
      feet, inches = feet_and_inches(BigDecimal(cm.to_s))
      "#{feet} ft #{inches.to_f.round} in"
    end
  end
end
