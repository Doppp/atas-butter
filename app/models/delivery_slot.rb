class DeliverySlot < ApplicationRecord
  KINDS = %w[delivery pickup].freeze

  has_many :orders, dependent: :restrict_with_error

  validates :date, :window, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :capacity_slabs, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :for_delivery_date, ->(friday) { where(date: Production::Calendar.slot_dates_for(friday)) }

  def label
    "#{date.strftime('%a %-d %b %Y')} · #{kind.capitalize} #{window}"
  end

  def delivery_friday
    Production::Calendar.delivery_friday_for(date)
  end
end
