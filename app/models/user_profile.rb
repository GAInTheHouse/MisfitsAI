# frozen_string_literal: true

class UserProfile < ApplicationRecord
  belongs_to :user

  has_one_attached :avatar
  has_one_attached :pending_selfie
  # Confirmed photos of this user's face (issue #88). Kept until the user deletes them. Not the illustrated
  # avatar, and not the selfie that avatar generation purges.
  has_many_attached :face_references

  GENDERS = %w[female male other].freeze
  SKIN_TONES = %w[very_light light medium_light medium medium_dark dark].freeze
  COLOR_TONES = %w[warm cool neutral].freeze
  SIZES = %w[XS S M L XL XXL].freeze
  HAIR_STYLES = %w[short_straight short_wavy long_straight long_wavy curly_afro bald].freeze
  HAIR_COLORS = %w[black dark_brown light_brown auburn blonde red grey white].freeze
  BODY_TYPES = %w[slim average broad].freeze
  AVATAR_STATUSES = %w[none pending ready failed].freeze
  # Issue #56: the sizing system a shoe size is written in.
  SHOE_SIZE_SYSTEMS = %w[US UK EU India Other].freeze

  normalizes :shoe_size, with: ->(value) { value.strip.presence }
  normalizes :shoe_size_system, with: ->(value) { value.strip.presence }

  validates :gender, inclusion: { in: GENDERS }, allow_nil: true
  validate :gender_selected_for_onboarding, on: :onboarding
  validates :skin_tone, inclusion: { in: SKIN_TONES }, allow_nil: true
  validates :color_tone, inclusion: { in: COLOR_TONES }, allow_nil: true
  validates :top_size, :bottom_size, inclusion: { in: SIZES }, allow_nil: true
  validates :shoe_size, length: { maximum: 10 }, allow_nil: true
  validates :shoe_size_system, inclusion: { in: SHOE_SIZE_SYSTEMS }, allow_nil: true
  validate :shoe_size_system_given_with_size
  validates :hair_style, inclusion: { in: HAIR_STYLES }, allow_nil: true
  validates :hair_color, inclusion: { in: HAIR_COLORS }, allow_nil: true
  validates :body_type, inclusion: { in: BODY_TYPES }, allow_nil: true
  validates :avatar_status, inclusion: { in: AVATAR_STATUSES }
  validate :favorite_and_avoided_disjoint
  validate :birthday_format_valid
  before_validation { self.shoe_size_system = nil if shoe_size.blank? }

  # "10 (US)", or just "10" for a size saved before #56 without a system.
  def shoe_size_label
    return if shoe_size.blank?

    shoe_size_system ? "#{shoe_size} (#{shoe_size_system})" : shoe_size
  end

  # A size saved before #56 that still needs its system.
  def shoe_size_system_missing?
    shoe_size.present? && shoe_size_system.blank?
  end

  private

  # Required whenever the size or its system is set or changed. A size saved before #56 without a system does not
  # block saving the other size fields.
  def shoe_size_system_given_with_size
    return unless shoe_size_system_missing?
    return unless new_record? || will_save_change_to_shoe_size? || will_save_change_to_shoe_size_system?

    errors.add(:shoe_size_system, "Choose the sizing system for your shoe size (US, UK, EU, India or Other)")
  end

  def favorite_and_avoided_disjoint
    overlap = Array(favorite_colors) & Array(avoided_colors)
    return if overlap.empty?

    errors.add(:base, "A color can't be both favorite and avoided")
  end

  # Signup creates a profile before onboarding has an answer, so nil stays valid outside this context.
  def gender_selected_for_onboarding
    return if gender.present?

    errors.add(:gender, "Choose Women's, Men's, or Non-binary")
  end

  def birthday_format_valid
    raw = birthday_before_type_cast
    return if raw.blank?
    return if raw.is_a?(Date)
    Date.parse(raw.to_s)
  rescue Date::Error, TypeError, ArgumentError
    errors.add(:birthday, "Use YYYY-MM-DD format")
  end
end
