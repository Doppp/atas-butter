class ProductionWeek < ApplicationRecord
  STATUSES = %w[draft approved in_production done].freeze

  validates :delivery_date, presence: true, uniqueness: true
  validates :status, inclusion: { in: STATUSES }
  validate :delivery_date_is_delivery_weekday

  def self.for(friday) = find_or_initialize_by(delivery_date: friday)

  def calendar = Production::Calendar.new(delivery_date)

  # Recompute and store the plan. Approved plans are frozen until reopened.
  def refresh!(now: Time.current)
    raise ArgumentError, "plan is #{status}; reopen it before refreshing" unless status == "draft"
    update!(plan: Production::Planner.new(delivery_date, now:).call.as_json, planned_at: now)
  end

  private

  def delivery_date_is_delivery_weekday
    return if delivery_date.blank? || delivery_date == Production::Calendar.delivery_friday_for(delivery_date)
    errors.add(:delivery_date, "must be a #{Production::Settings.current.delivery_weekday.capitalize}")
  end
end
