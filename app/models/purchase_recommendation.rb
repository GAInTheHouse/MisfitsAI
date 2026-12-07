# frozen_string_literal: true

class PurchaseRecommendation < ApplicationRecord
  STATUSES = %w[active purchased dismissed].freeze

  belongs_to :user
  belongs_to :purchased_garment, class_name: "Garment", optional: true
  has_many :events, class_name: "PurchaseRecommendationEvent", dependent: :destroy

  validates :gap_key, :title, :category, presence: true
  validates :category, inclusion: { in: Garment::CATEGORIES }
  validates :status, inclusion: { in: STATUSES }

  scope :active, -> { where(status: "active").order(impact_score: :desc, created_at: :desc) }
  scope :purchased, -> { where(status: "purchased").order(purchased_at: :desc) }

  def active? = status == "active"
  def purchased? = status == "purchased"
  def dismissed? = status == "dismissed"

  def option_at(index)
    idx = Integer(index)
    return nil if idx.negative?

    options[idx]
  rescue ArgumentError, TypeError
    nil
  end
end
