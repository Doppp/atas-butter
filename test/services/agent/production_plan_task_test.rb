require "test_helper"

class Agent::ProductionPlanTaskTest < ActiveSupport::TestCase
  setup do
    travel_to Time.zone.parse("2026-12-01 09:00")
    # Rising Kombu demand over four weeks, then this week's orders.
    [ 28, 21, 14, 7 ].each_with_index { |days, i| create_order(items: { "KB-50" => 40 + i * 10 }, slot: slot(date: FRIDAY - days)) }
    create_order(items: { "KB-50" => 80, "SA-50" => 12, "YZ-25" => 4 })
    @week = ProductionWeek.for(FRIDAY)
  end

  def runner(*script) = Agent::Runner.new(provider: Agent::MockProvider.new(script:), max_attempts: 3)

  test "a good proposal passes the rules first time and waits for approval" do
    run = runner(nil).run(:production_plan, @week)
    assert_equal "succeeded", run.status
    assert_equal 1, run.attempts.size
    proposal = run.proposals.sole
    assert proposal.pending?
    assert proposal.payload["buffer"]["KB-50"].between?(1, 8), "trending Kombu gets a bounded buffer"
    assert @week.reload.draft?, "nothing changes until a human approves"
  end

  test "each bad proposal is caught by the rules, then retried" do
    {
      over_capacity: /exceeds 10% of ordered|over the weekly maximum/,
      under_production: /fewer than the 80 ordered/,
      wrong_churns: /salted churns: rules give/,
      unknown_sku: /unknown or non-slab SKU "TR-50"/,
      malformed: /Unparseable output/
    }.each do |fault, message|
      run = runner(fault, nil).run(:production_plan, @week)
      assert_equal "succeeded", run.status, fault
      assert_match message, run.attempts.first["errors"].join(" "), fault
      assert_equal fault.to_s, run.attempts.first["fault"]
      assert_empty run.attempts.last["errors"]
    end
  end

  test "provider errors and timeouts are retried; persistent failure falls back to the rules" do
    run = runner(:timeout, :provider_error, :malformed).run(:production_plan, @week)
    assert_equal "fallback", run.status
    assert_equal %w[timeout provider_error malformed], run.injected_faults
    assert_equal Agent.config[:timeout_ms], run.attempts.first["latency_ms"], "a timeout records the full wait"
    proposal = run.proposals.sole
    assert proposal.from_fallback
    assert_empty proposal.payload["buffer"]
    assert_match(/Needs a human check/, run.notes.last)
  end

  test "approving applies the buffer and freezes the plan; rejecting needs a reason" do
    proposal = runner(nil).run(:production_plan, @week).proposals.sole
    assert_raises(Agent::Decision::Error) { Agent::Decision.reject!(proposal, by: "ops", reason: " ") }
    Agent::Decision.approve!(proposal, by: "ops")
    week = @week.reload
    assert_equal "approved", week.status
    assert_equal proposal.payload["buffer"], week.buffer
    kb = week.plan["lines"].find { |l| l["sku"] == "KB-50" }
    assert_equal 80 + proposal.payload["buffer"]["KB-50"], kb["quantity"]
  end

  test "a new proposal supersedes the pending one for the same week" do
    first = runner(nil).run(:production_plan, @week).proposals.sole
    runner(nil).run(:production_plan, @week)
    assert_equal "superseded", first.reload.status
  end
end
