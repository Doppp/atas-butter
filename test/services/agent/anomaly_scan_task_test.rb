require "test_helper"

class Agent::AnomalyScanTaskTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  setup do
    travel_to Time.zone.parse("2026-12-03 09:00")
    t = Time.zone.parse("2026-12-01 10:00")
    @a = create_order(items: { "KB-50" => 2 }, placed_at: t)
    @b = create_order(items: { "KB-50" => 2 }, placed_at: t + 3.minutes)
    @b.update!(customer: @a.customer)                                                    # duplicate
    @big = create_order(items: { "KB-50" => 30 })                                         # unusual quantity
    @late = create_order(items: { "TP" => 1 }, status: "pending_payment", placed_at: t - 1.day) # unpaid past deadline
    @pc = create_order(items: { "SA-50" => 1 })
    @pc.update!(postcode: "1234")                                                         # bad postcode
    create_order(items: { "SA-50" => 1 }).update!(postcode: "520111")
    @week = ProductionWeek.for(FRIDAY)
  end

  def runner(*script) = Agent::Runner.new(provider: Agent::MockProvider.new(script:), max_attempts: 3)

  test "confirms the agent's findings and proposes an action for each" do
    run = runner(nil).run(:anomaly_scan, @week)
    assert_equal "succeeded", run.status
    kinds = Anomaly.pluck(:kind).sort
    assert_equal %w[duplicate_order postcode_mismatch unpaid_past_deadline unusual_quantity], kinds
    assert Anomaly.all.all? { |a| a.detected_by == "agent" }
    assert_equal 4, run.proposals.pending.count
  end

  test "hallucinated orders are errors and trigger a retry" do
    run = runner(:hallucinated_order, nil).run(:anomaly_scan, @week)
    assert_match(/AT-9999 isn't an order in this week/, run.attempts.first["errors"].join)
    assert_equal 2, run.attempts.size
  end

  test "false positives are dropped and misses are added by the rules" do
    run = runner(:false_positive).run(:anomaly_scan, @week)
    assert(run.notes.any? { |n| n.start_with?("Rejected by rules: unusual quantity") })
    assert_equal 4, Anomaly.count

    Anomaly.delete_all
    Proposal.delete_all
    run = runner(:miss).run(:anomaly_scan, @week)
    assert(run.notes.any? { |n| n.start_with?("Added by rules (agent missed)") })
    assert_equal 4, Anomaly.count
    assert_equal 1, Anomaly.where(detected_by: "rules").count
  end

  test "re-scanning doesn't duplicate open anomalies" do
    runner(nil).run(:anomaly_scan, @week)
    runner(nil).run(:anomaly_scan, @week)
    assert_equal 4, Anomaly.count
    assert_equal 4, Proposal.count
  end

  test "approving actions changes orders; rejecting dismisses as a false positive" do
    runner(nil).run(:anomaly_scan, @week)
    dup = Proposal.find_by!(subject: Anomaly.find_by!(kind: "duplicate_order"))
    Agent::Decision.approve!(dup, by: "ops")
    assert @b.reload.cancelled?, "the later duplicate is cancelled"
    refute @a.reload.cancelled?

    chase = Proposal.find_by!(subject: Anomaly.find_by!(kind: "unpaid_past_deadline"))
    assert_enqueued_with(job: AgentRunJob) { Agent::Decision.approve!(chase, by: "ops") }

    qty = Proposal.find_by!(subject: Anomaly.find_by!(kind: "unusual_quantity"))
    Agent::Decision.reject!(qty, by: "ops", reason: "Known caterer, confirmed by phone")
    assert_equal "dismissed", qty.subject.reload.status
  end

  test "the generator's planted problems are all found" do
    Demo::Generator.call(seed: 3, today: Date.new(2026, 11, 30), past_weeks: 1, future_weeks: 1, with_agent: false)
    travel_to Time.zone.parse("2026-11-30 09:00")
    runner(nil).run(:anomaly_scan, ProductionWeek.find_by!(delivery_date: FRIDAY))
    assert_equal Anomaly::KINDS.sort, Anomaly.distinct.pluck(:kind).sort
  end
end
