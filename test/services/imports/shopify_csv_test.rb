require "test_helper"

class Imports::ShopifyCsvTest < ActiveSupport::TestCase
  def import = Imports::ShopifyCsv.call(file_fixture("shopify_orders.csv").read, filename: "shopify_orders.csv")

  test "imports valid rows and records bad ones" do
    batch = import
    assert_equal 6, batch.rows_count
    assert_equal 4, batch.created_count
    assert_equal 2, batch.row_errors.size
    assert_match(/unknown item "Truffle Butter - 50g"/, batch.row_errors.first["error"])
    assert_match(/needs 3 flavours/, batch.row_errors.last["error"])
    refute Order.exists?(number: "AT-5005"), "failed rows are not half-imported"
  end

  test "maps statuses, slots, money and the PayNow deadline" do
    import
    paid = Order.find_by!(number: "AT-5001")
    assert paid.paid?
    assert_equal 5700, paid.total_cents
    assert_equal "delivery", paid.delivery_slot.kind
    assert_equal Date.new(2026, 12, 11), paid.delivery_slot.date

    pending = Order.find_by!(number: "AT-5002")
    assert pending.pending_payment?
    assert_equal "pickup", pending.delivery_slot.kind
    assert_equal "ONEYEAR", pending.promo_code
    assert_equal Time.zone.parse("2026-12-03 23:59:59"), pending.payment_due_at.change(usec: 0)
    assert Order.find_by!(number: "AT-5004").cancelled?
  end

  test "box titles become chosen flavours" do
    import
    box = Order.find_by!(number: "AT-5002").line_items.find { |li| li.sku.box? }
    assert_equal({ "KB-50" => 1, "SM-50" => 1, "YZ-50" => 1 }, box.slab_requirements.transform_keys(&:code))
  end

  test "re-importing is idempotent" do
    import
    second = import
    assert_equal 0, second.created_count
    assert_equal 4, second.skipped_count
    assert_equal 4, Order.count
  end

  test "imported orders feed the production plan" do
    import
    p = Production::Planner.new(FRIDAY, now: Time.zone.parse("2026-12-02 22:00")).call
    lines = p.lines.to_h { |l| [ l.sku.code, l.quantity ] }
    # AT-5001: 3 KB-50, 2 YZ-25 · AT-5002: box KB/SM/YZ + taster pack · AT-5003: 2 party packs
    assert_equal 3 + 1 + 2, lines["KB-50"]
    assert_equal 2 + 1, lines["YZ-25"]
    assert_equal 2, lines["ML-50"], "only the party packs' mala; the voided 6 x mala order is excluded"
    assert_equal 1, p.totals[:buttermilk_ordered_units]
  end
end
