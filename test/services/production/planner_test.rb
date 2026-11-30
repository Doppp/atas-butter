require "test_helper"

class Production::PlannerTest < ActiveSupport::TestCase
  NOW = Time.zone.parse("2026-11-30 09:00") # the Monday before; purchases are still on time

  def plan(now: NOW) = Production::Planner.new(FRIDAY, now:).call

  test "replays the Butter Calculator's two batches" do
    create_order(items: { "SA-50" => 18, "GU-50" => 20, "YZ-50" => 16, "KB-50" => 90, "ML-50" => 27 })
    create_order(items: { "GU-50" => 8, "YZ-50" => 4, "KB-50" => 53, "ML-50" => 7 }, slot: slot(kind: "pickup", window: "13:00-18:00"))
    p = plan

    salted, unsalted = p.batch(:salted), p.batch(:unsalted)
    assert_equal BigDecimal("2809.09"), salted[:butter_needed_g].round(2)    # calculator "First Batch"
    assert_equal BigDecimal("6996.30"), unsalted[:butter_needed_g].round(2)  # calculator "Second Batch"
    assert_equal BigDecimal("9805.39"), p.totals[:butter_g].round(2)         # calculator "Total"
    assert_equal %w[SA GU YZ], salted[:flavours]
    assert_equal %w[KB ML], unsalted[:flavours]

    assert_equal 2, salted[:churns]       # 2809 g / 1800 g per churn
    assert_equal 4, unsalted[:churns]
    assert_equal BigDecimal("790.91"), salted[:leftover_g].round(2)
    assert_equal 6, p.totals[:churns]
    assert_equal BigDecimal("24000"), p.ingredient(:cream)[:required]       # 6 churns × 1800 g / 0.45

    assert_equal BigDecimal("14.05"), p.ingredient(:fine_sea_salt)[:required].round(2)
    assert_equal 19, p.ingredient(:sea_salt_flakes)[:required].round(2)
    assert_equal BigDecimal("1853.70"), p.ingredient(:kombu_paste)[:required].round(2)
    assert_equal 2, p.slots.size
  end

  test "packs and boxes expand into the slabs they contain" do
    create_order(items: { "TP" => 2, "OF" => 1 }, boxes: [ %w[KB KB SM] ])
    lines = plan.lines.to_h { |l| [ l.sku.code, l.quantity ] }
    assert_equal 2, lines["US-25"]                 # taster pack: one 25 g of each flavour
    assert_equal 2, lines["YZ-25"]
    assert_equal 3, lines["KB-50"]                 # 1 from Our Faves + 2 from the box
    assert_equal 2, lines["SM-50"]
    assert_equal 14 + 2 + 3, plan.totals[:slabs]   # 2 taster packs + Our Faves + 1 box
  end

  test "only producible orders count" do
    create_order(items: { "KB-50" => 10 })
    create_order(items: { "KB-50" => 5 }, status: "cancelled")
    create_order(items: { "KB-50" => 4 }, status: "pending_payment", payment_due_at: NOW + 1.day)
    create_order(items: { "KB-50" => 3 }, status: "pending_payment", payment_due_at: NOW - 1.hour) # past PayNow deadline
    create_order(items: { "KB-50" => 7 }, slot: slot(date: FRIDAY + 7))                            # next week
    assert_equal 14, plan.totals[:slabs]
    Production::Settings.with(count_pending_orders: false) { assert_equal 10, plan.totals[:slabs] }
  end

  test "Saturday pickups belong to the Friday's production run" do
    create_order(items: { "SA-50" => 3 }, slot: slot(date: FRIDAY + 1, kind: "pickup", window: "13:00-16:00"))
    assert_equal 3, plan.totals[:slabs]
  end

  test "schedule and purchase order-by dates" do
    create_order(items: { "KB-50" => 10, "YZ-50" => 10 })
    p = plan
    assert_equal Date.new(2026, 12, 7), p.schedule.find { |s| s[:stage] == "ferment" }[:date]
    cream = p.ingredient(:cream)
    assert_equal Date.new(2026, 12, 7), cream[:needed_on]   # needed for Monday's fermentation
    assert_equal Date.new(2026, 12, 6), cream[:order_by]    # Sunday, after Saturday's cut-off: dairy delivers 7 days
    kombu = p.ingredient(:kombu_paste)
    assert_equal Date.new(2026, 12, 10), kombu[:needed_on]  # needed for Thursday's flavouring
    assert_equal Date.new(2026, 12, 7), kombu[:order_by]    # 3 working days
    assert_equal 1, kombu[:packs]
    assert_empty p.warning_codes & %w[late_purchase]
  end

  test "stock on hand reduces what has to be bought" do
    create_order(items: { "KB-50" => 10 })                  # 129.63 g kombu paste
    Ingredient.find_by!(key: "kombu_paste").update!(on_hand: 500)
    k = plan.ingredient(:kombu_paste)
    assert_equal 0, k[:shortfall]
    assert_equal 0, k[:packs]
  end

  test "warns about late purchases, churn capacity, slot capacity, MOQ and buttermilk" do
    Ingredient.find_by!(key: "sea_salt_flakes").update!(on_hand: 0)
    create_order(items: { "KB-50" => 260, "BM" => 30, "SA-50" => 10 })
    p = plan(now: Time.zone.parse("2026-12-07 08:00"))      # Monday morning: too late for 3-day lead items
    assert_includes p.warning_codes, "late_purchase"
    assert_includes p.warning_codes, "slot_over_capacity"   # 270 slabs vs 250
    assert_includes p.warning_codes, "buttermilk_short"     # 30 L vs ~5 churns × 1.7 L
    assert_includes p.warning_codes, "below_moq"            # one tub of flakes < $150
    assert_includes p.warning_codes, "after_cutoff"

    create_order(items: { "SA-50" => 400 })
    assert_includes plan.warning_codes, "over_churn_capacity"
  end

  test "an empty week produces an empty plan" do
    p = plan
    assert_equal 0, p.totals[:churns]
    assert_empty p.ingredients
  end

  test "plans serialise for storage and approval" do
    create_order(items: { "GU-50" => 28 })
    week = ProductionWeek.for(FRIDAY)
    week.refresh!(now: NOW)
    assert_equal 1000.0, week.reload.plan["flavours"].first["butter_g"]
    assert_equal "2026-12-07", week.plan["schedule"].find { |s| s["stage"] == "ferment" }["date"]
    week.update!(status: "approved")
    assert_raises(ArgumentError) { week.refresh! }
  end

  test "production weeks must be Fridays" do
    refute ProductionWeek.new(delivery_date: FRIDAY + 1).valid?
  end
end
