class Promo < ApplicationRecord
  TYPES = %w[percent fixed].freeze

  has_many :eligibilities, class_name: "PromoEligibility", dependent: :destroy
  has_many :orders, dependent: :restrict_with_error

  normalizes :code, with: ->(c) { c.strip.upcase }
  validates :code, presence: true, uniqueness: true
  validates :discount_type, inclusion: { in: TYPES }
  validates :percent_off, numericality: { greater_than: 0, less_than_or_equal_to: 100 }, if: -> { discount_type == "percent" }
  validates :amount_off_cents, numericality: { only_integer: true, greater_than: 0 }, if: -> { discount_type == "fixed" }
  validate :one_value_only

  def label = discount_type == "percent" ? "#{percent_off.to_f.to_s.sub(/\.0\z/, '')}% off" : "$#{format('%.2f', amount_off_cents / 100.0)} off"

  private

  def one_value_only
    other = discount_type == "percent" ? amount_off_cents : percent_off
    errors.add(:base, "set only the value for a #{discount_type} promo") if other.present?
  end
end
