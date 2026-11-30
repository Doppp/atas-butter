require "test_helper"

class Production::CalendarTest < ActiveSupport::TestCase
  Cal = Production::Calendar

  test "weekly rhythm: cut-off Saturday, ferment Monday, churn Wednesday, pack Thursday, deliver Friday" do
    c = Cal.new(FRIDAY)
    assert_equal Date.new(2026, 12, 5), c.date_for(:order_cutoff)
    assert c.date_for(:order_cutoff).saturday?
    assert c.date_for(:ferment).monday?
    assert c.date_for(:churn).wednesday?
    assert c.date_for(:flavour).thursday?
    assert_equal Time.zone.parse("2026-12-05 23:59:59"), c.order_cutoff_at.change(usec: 0)
    assert_equal %w[order_cutoff ferment churn flavour deliver], c.schedule.map { |s| s[:stage] }
  end

  test "every slot date maps to its production Friday" do
    assert_equal FRIDAY, Cal.delivery_friday_for(FRIDAY)
    assert_equal FRIDAY, Cal.delivery_friday_for(FRIDAY + 1)  # Saturday pickup
    assert_equal FRIDAY, Cal.delivery_friday_for(FRIDAY + 2)  # Sunday
    assert_equal FRIDAY, Cal.delivery_friday_for(FRIDAY - 4)  # Monday rounds forward
    assert_equal FRIDAY, Cal.delivery_friday_for(FRIDAY - 1)
  end

  test "orders after Saturday's cut-off roll to the following Friday" do
    assert_equal FRIDAY, Cal.next_open_delivery_date(Time.zone.parse("2026-12-05 23:00"))
    assert_equal FRIDAY + 7, Cal.next_open_delivery_date(Time.zone.parse("2026-12-06 00:01"))
    assert_equal FRIDAY, Cal.next_open_delivery_date(Time.zone.parse("2026-12-04 15:00")) # Friday after its own cut-off
  end

  test "the current run is this week's Friday until it has passed" do
    assert_equal FRIDAY, Cal.current_delivery_date(Date.new(2026, 12, 7))
    assert_equal FRIDAY, Cal.current_delivery_date(FRIDAY)
    assert_equal FRIDAY + 7, Cal.current_delivery_date(FRIDAY + 1)
  end

  test "supplier order-by dates count back working days" do
    monday = Date.new(2026, 12, 7)
    assert_equal Date.new(2026, 12, 3), Cal.order_by(monday, 2)  # Thu, skipping the weekend
    assert_equal Date.new(2026, 12, 4), Cal.order_by(monday, 1)  # Fri
    assert_equal Date.new(2026, 12, 9), Cal.order_by(Date.new(2026, 12, 10), 1)
    assert_equal Date.new(2026, 12, 6), Cal.order_by(monday, 1, weekends: true) # dairy delivers on Sundays
  end

  test "best before is 21 days after churning" do
    assert_equal Date.new(2026, 12, 30), Cal.new(FRIDAY).best_before
  end
end
