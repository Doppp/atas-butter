class Order < ApplicationRecord
  CHANNELS = %w[shopify form manual b2b gift_box].freeze
  STATUSES = %w[pending_payment paid cancelled expired refunded].freeze
  # Orders whose slabs must be produced. Pending orders are included when
  # config/production.yml `count_pending_orders` is true (still within payment deadline).
  PRODUCIBLE = %w[paid].freeze

  belongs_to :customer
  belongs_to :delivery_slot
  belongs_to :import_batch, optional: true
  belongs_to :promo, optional: true
  has_many :line_items, dependent: :destroy

  validates :number, presence: true, uniqueness: true
  validates :channel, inclusion: { in: CHANNELS }
  validates :status, inclusion: { in: STATUSES }
  validates :placed_at, presence: true

  scope :for_delivery_date, ->(friday) { joins(:delivery_slot).merge(DeliverySlot.for_delivery_date(friday)) }

  def self.producible(count_pending: Production::Settings.current.count_pending_orders, now: Time.current)
    paid = where(status: "paid")
    return paid unless count_pending
    paid.or(where(status: "pending_payment").where("orders.payment_due_at IS NULL OR orders.payment_due_at >= ?", now))
  end

  STATUSES.each { |s| define_method(:"#{s}?") { status == s } }
end
