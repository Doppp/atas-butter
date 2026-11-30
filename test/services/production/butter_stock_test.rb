require "test_helper"

class Production::ButterStockTest < ActiveSupport::TestCase
  NOW = Time.zone.parse("2026-11-30 09:00")
  WEEK2 = FRIDAY + 7
  WEEK3 = FRIDAY + 14

  def plan(friday, week: nil) = Production::Planner.new(friday, now: NOW, week:).call
  def approve(friday) = ProductionWeek.for(friday).tap { |w| w.approve!(by: "test", now: NOW) }

  test "an approved week's leftover is used first the following week" do
    create_order(items: { "KB-50" => 10 })                         # 370.37 g → 1 churn, 1429.63 g left over
    week1 = approve(FRIDAY)
    lot = week1.butter_lots.sole
    assert_equal BigDecimal("1429.63"), lot.initial_g.round(2)
    assert_equal Date.new(2026, 12, 9), lot.churned_on
    assert_equal Date.new(2026, 12, 23), lot.usable_until          # 14 days after churning

    create_order(items: { "SA-50" => 40 }, slot: slot(date: WEEK2)) # 2000 g salted
    p = plan(WEEK2)
    salted = p.batch(:salted)
    assert_equal BigDecimal("1429.63"), salted[:stock_used_g].round(2)
    assert_equal 1, salted[:churns], "2 churns without the carried butter"
    assert_equal BigDecimal("1429.63"), p.totals[:stock_used_g].round(2)
  end

  test "approving records the allocation so the same butter is not used twice" do
    ButterLot.create!(churned_on: FRIDAY - 2, usable_until: WEEK3 + 7, initial_g: 1000, note: "Opening stock")
    create_order(items: { "US-50" => 16 }, slot: slot(date: WEEK2))  # 800 g
    create_order(items: { "US-50" => 16 }, slot: slot(date: WEEK3))  # 800 g

    assert_equal 800, plan(WEEK3).totals[:stock_used_g], "before week 2 is approved, week 3 sees the whole lot"
    week2 = approve(WEEK2)
    assert_equal 800, week2.butter_allocations.sole.grams
    assert_equal 200, plan(WEEK3).totals[:stock_used_g]
  end

  test "butter past its usable date is not offered, and expiring butter is flagged" do
    create_order(items: { "KB-50" => 10 })
    approve(FRIDAY)                                               # lot usable until Wed 23 Dec
    create_order(items: { "KB-50" => 1 }, slot: slot(date: WEEK3))  # flavoured Thu 24 Dec
    assert_empty plan(WEEK3).stock

    p = plan(WEEK2)                                               # nothing ordered for week 2
    assert_includes p.warning_codes, "butter_expiring"
    assert_equal 1, p.stock.size
  end

  test "slabs made from carried butter take its churn date for shelf life" do
    create_order(items: { "KB-50" => 10 })
    approve(FRIDAY)                                               # churned Wed 9 Dec
    create_order(items: { "SA-50" => 10 }, slot: slot(date: WEEK2))
    p = plan(WEEK2)
    assert_equal 0, p.totals[:churns], "500 g is covered by stock alone"
    assert_equal Date.new(2026, 12, 30), p.best_before            # 9 Dec + 21, not 16 Dec + 21
  end

  test "stock goes to whichever base saves a churn" do
    lot = ButterLot.new(id: 1, churned_on: FRIDAY, usable_until: WEEK2, initial_g: 300)
    available = [ Production::ButterStock::Available.new(lot:, available_g: BigDecimal(300)) ]
    needs = { "salted" => BigDecimal(1700), "unsalted" => BigDecimal(1900) }
    result = Production::ButterStock.allocate(needs, available, per_churn: BigDecimal(1800))
    # Salted first would leave 1400 g + 1900 g = 3 churns; giving it to unsalted gives 1700 g + 1600 g = 2.
    assert_equal 2, result[:churns]
    assert_equal 300, result[:uses]["unsalted"].sum(&:grams)
    assert_empty result[:uses]["salted"]
  end

  test "reopening releases stock, unless a later approved week depends on it" do
    create_order(items: { "KB-50" => 10 })
    week1 = approve(FRIDAY)
    create_order(items: { "SA-50" => 10 }, slot: slot(date: WEEK2))
    week2 = approve(WEEK2)

    error = assert_raises(ArgumentError) { week1.reopen! }
    assert_match(/later approved week/, error.message)

    week2.reopen!
    assert_empty week2.butter_allocations.reload
    week1.reopen!
    assert_empty ButterLot.all
    assert week1.reload.draft?
  end
end
