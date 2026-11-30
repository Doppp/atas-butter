class ButterLot < ApplicationRecord
  belongs_to :production_week, optional: true
  has_many :allocations, class_name: "ButterAllocation", dependent: :restrict_with_error

  validates :churned_on, :usable_until, presence: true
  validates :initial_g, numericality: { greater_than: 0 }

  # Lots that can be used on `date`, oldest (soonest to expire) first.
  scope :usable_on, ->(date) { where(churned_on: ..date, usable_until: date..).order(:usable_until, :id) }

  def source_label = production_week ? "Leftover from #{production_week.delivery_date.strftime('%-d %b')}" : (note.presence || "Opening stock")

  # Grams not yet allocated, ignoring allocations made by `except_week`.
  def remaining_g(except_week: nil)
    used = allocations.reject { |a| except_week && a.production_week_id == except_week.id }.sum(BigDecimal(0), &:grams)
    initial_g - used
  end
end
