class Anomaly < ApplicationRecord
  KINDS = %w[over_capacity duplicate_order unpaid_past_deadline promo_misuse unusual_quantity postcode_mismatch].freeze
  STATUSES = %w[open resolved dismissed].freeze

  belongs_to :subject, polymorphic: true

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :fingerprint, presence: true, uniqueness: true

  scope :open, -> { where(status: "open") }

  def order_numbers = Array(details["order_numbers"])
end
