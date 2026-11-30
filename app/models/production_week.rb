class ProductionWeek < ApplicationRecord
  STATUSES = %w[draft approved in_production done].freeze

  has_many :butter_lots, dependent: :restrict_with_error          # leftover this week produced
  has_many :butter_allocations, dependent: :restrict_with_error   # carried-over butter this week uses

  validates :delivery_date, presence: true, uniqueness: true
  validates :status, inclusion: { in: STATUSES }
  validate :delivery_date_is_delivery_weekday

  def self.for(friday) = find_or_initialize_by(delivery_date: friday)

  def calendar = Production::Calendar.new(delivery_date)

  def draft? = status == "draft"

  # Recompute and store the plan. Approved plans are frozen until reopened.
  def refresh!(now: Time.current)
    raise ArgumentError, "plan is #{status}; reopen it before refreshing" unless draft?
    update!(plan: planner(now).call.as_json, planned_at: now)
  end

  # Freeze the plan and move butter stock: take the carried-over butter it uses,
  # and record its leftover as a new lot for later weeks. The plan is recomputed
  # inside the transaction, so stock taken by another week in the meantime is respected.
  # buffer: extra slabs on top of orders (from an approved agent proposal).
  def approve!(by:, now: Time.current, buffer: {})
    raise ArgumentError, "plan is already #{status}" unless draft?
    transaction do
      self.buffer = buffer.to_h
      save!
      result = planner(now).call
      result.stock_uses.each { |lot, grams| butter_allocations.create!(butter_lot: lot, grams:) }
      cf = result.carry_forward
      butter_lots.create!(churned_on: cf[:churned_on], usable_until: cf[:usable_until], initial_g: cf[:grams]) if cf[:grams].positive?
      update!(status: "approved", plan: result.as_json, planned_at: now, approved_at: now, approved_by: by)
    end
  end

  # Back to draft. Refused if a later approved week already uses this week's leftover.
  def reopen!
    raise ArgumentError, "only approved plans can be reopened" unless status == "approved"
    transaction do
      if butter_lots.joins(:allocations).exists?
        raise ArgumentError, "a later approved week uses this week's leftover butter; reopen that week first"
      end
      butter_lots.destroy_all
      butter_allocations.destroy_all
      update!(status: "draft", approved_at: nil, approved_by: nil, buffer: {})
    end
  end

  private

  def planner(now) = Production::Planner.new(delivery_date, now:, week: (self if persisted?), buffer: buffer || {})

  def delivery_date_is_delivery_weekday
    return if delivery_date.blank? || delivery_date == Production::Calendar.delivery_friday_for(delivery_date)
    errors.add(:delivery_date, "must be a #{Production::Settings.current.delivery_weekday.capitalize}")
  end
end
