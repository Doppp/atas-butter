require "test_helper"

class Agent::CustomerMessageTaskTest < ActiveSupport::TestCase
  setup do
    travel_to Time.zone.parse("2026-12-01 09:00")
    @paid = create_order(items: { "KB-50" => 2, "SM-25" => 1 }, placed_at: Time.zone.parse("2026-11-29 10:00"))
    @paid.update!(subtotal_cents: 2_600, delivery_fee_cents: 800, total_cents: 3_400, postcode: "520111")
  end

  def runner(*script) = Agent::Runner.new(provider: Agent::MockProvider.new(script:), max_attempts: 3)

  test "drafts a reminder from the order's facts and holds it for approval" do
    run = runner(nil).run(:customer_message, @paid, kind: "reminder")
    assert_equal "succeeded", run.status
    message = run.proposals.sole.subject
    assert_equal "draft", message.status
    assert_includes message.body, @paid.number
    assert_includes message.body, "Friday 11 December"
    assert_includes message.body, @paid.customer.name.split.first
  end

  test "rules catch every message fault" do
    {
      wrong_price: /isn't a price on this order/,
      wrong_date: /isn't this order's date/,
      missing_order_number: /doesn't mention order/,
      placeholder_leak: /unfilled placeholder/,
      overpromise: /Only a human can offer/,
      malformed: /Unparseable/
    }.each do |fault, message|
      order = fault == :wrong_price ? @paid : @paid
      kind = %i[wrong_price wrong_date].include?(fault) ? "confirmation" : "reminder"
      order.update!(status: "pending_payment") if kind == "confirmation"
      order.update!(status: "paid") if kind == "reminder"
      run = runner(fault, nil).run(:customer_message, order, kind:)
      assert_match message, run.attempts.first["errors"].join(" "), fault
      assert_equal "succeeded", run.status, fault
    end
  end

  test "preconditions: no reminder for unpaid orders, no chaser for paid ones" do
    run = runner(nil, nil, nil).run(:customer_message, @paid, kind: "payment_chaser")
    assert_equal "failed", run.status, "even the fallback can't send a chaser for a paid order"
    assert_match(/isn't awaiting payment/, run.error)
  end

  test "approving 'sends' to the outbox; rejecting marks the draft rejected" do
    p1 = runner(nil).run(:customer_message, @paid, kind: "reminder").proposals.sole
    Agent::Decision.approve!(p1, by: "ops")
    assert_equal "sent", p1.subject.reload.status
    p2 = runner(nil).run(:customer_message, @paid, kind: "reminder").proposals.sole
    Agent::Decision.reject!(p2, by: "ops", reason: "Already reminded on WhatsApp")
    assert_equal "rejected", p2.subject.reload.status
    assert_equal "Already reminded on WhatsApp", p2.reload.rejection_reason
  end

  test "replies to a customer issue without promising compensation" do
    inbound = Message.create!(order: @paid, direction: "inbound", kind: "customer_issue", status: "received",
                              body: "My butter arrived soft. Can I get a refund?")
    run = runner(:overpromise, nil).run(:customer_message, @paid, kind: "delivery_issue_reply", in_reply_to_id: inbound.id)
    assert_match(/Only a human can offer/, run.attempts.first["errors"].join)
    reply = run.proposals.sole.subject
    assert_equal inbound, reply.in_reply_to
    assert_no_match(/refund|voucher/i, reply.body)
  end
end
