require "test_helper"

class Demo::GeneratorTest < ActiveSupport::TestCase
  TODAY = Date.new(2026, 11, 30) # a Monday

  def generate(seed: 7, with_agent: false) = Demo::Generator.call(seed:, today: TODAY, past_weeks: 2, future_weeks: 1, with_agent:)

  test "seeds agent history: decided and pending proposals, customer issues" do
    travel_to Time.zone.parse("#{TODAY} 09:00")
    generate(with_agent: true)
    assert AgentRun.where(task: "customer_message").exists?
    assert Proposal.where(status: "approved").exists?
    assert Proposal.where(status: "rejected").where.not(rejection_reason: nil).exists?
    assert Proposal.pending.where(kind: "production_plan").exists?
    assert Proposal.pending.where(kind: "anomaly_action").exists?
    assert_equal 3, Message.inbound.count
  end

  test "every order has butter, and the outbox shows realistic send times" do
    generate(with_agent: true)
    extras = Sku.where(code: %w[BM CR BAG]).ids
    assert Order.where(channel: "shopify").none? { |o| o.line_items.all? { |l| extras.include?(l.sku_id) } }
    sent = Message.outbound.where(status: "sent").pluck(:sent_at)
    assert sent.size > 1
    assert_equal sent.size, sent.uniq.size, "each message has its own send time"
    assert sent.all? { |t| t < Time.current }
    assert Customer.find_by!(name: "Kopi & Co.").business?
  end

  test "is deterministic for a seed" do
    generate
    first = Order.order(:number).pluck(:number, :total_cents, :status)
    generate
    assert_equal first, Order.order(:number).pluck(:number, :total_cents, :status)
  end

  test "uses only synthetic contact details" do
    generate
    assert Customer.where.not("email LIKE ?", "%example.com").none?
    assert Customer.where.not(phone: nil).where.not("phone LIKE ?", "+65 0000 %").none?
  end

  test "past weeks are done, this week is in production, future weeks are draft" do
    generate
    statuses = ProductionWeek.order(:delivery_date).pluck(:delivery_date, :status).to_h
    assert_equal "done", statuses[Date.new(2026, 11, 20)]
    assert_equal "in_production", statuses[Date.new(2026, 12, 4)]
    assert_equal "draft", statuses[Date.new(2026, 12, 11)]
    assert ButterLot.any?, "leftover butter carried between approved weeks"
  end

  test "plants the problems the anomaly agent should find" do
    generate
    next_week = Order.for_delivery_date(Date.new(2026, 12, 11))
    assert next_week.where(status: "pending_payment").where(payment_due_at: ...Time.zone.parse("#{TODAY} 09:00")).count >= 2
    assert next_week.joins(:line_items).where(line_items: { quantity: 36.. }).exists?
    assert next_week.where("length(postcode) <> 6").exists?
    assert next_week.where(channel: "b2b").where.not(capacity_override_reason: nil).exists?
    dupes = next_week.includes(:line_items).group_by(&:customer_id).values.select { |os| os.size > 1 }
    assert dupes.any?
  end
end
