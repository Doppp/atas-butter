require "test_helper"

class AgentRunStatsTest < ActiveSupport::TestCase
  def run_with(status, attempts, purpose: "live")
    AgentRun.create!(task: "anomaly_scan", provider: "mock", purpose:, status:,
                     attempts: Array.new(attempts) { |i| { "n" => i + 1 } }, latency_ms: 1000)
  end

  def proposal(run, status)
    week = ProductionWeek.for(FRIDAY).tap(&:save!)
    Proposal.create!(agent_run: run, kind: "production_plan", subject: week, summary: "x", status:,
                     rejection_reason: (status == "rejected" ? "no" : nil))
  end

  test "first try counts runs right without a retry; approvals count people's decisions" do
    a = run_with("succeeded", 1)
    b = run_with("succeeded", 1)
    c = run_with("succeeded", 2)          # caught, then fixed
    run_with("fallback", 3)
    run_with("succeeded", 1, purpose: "eval") # evals excluded
    run_with("running", 0)                    # unfinished excluded
    proposal(a, "approved")
    proposal(b, "approved")
    proposal(c, "rejected")
    proposal(c, "superseded")                 # not a decision

    s = AgentRun.stats
    assert_equal 4, s[:total]
    assert_equal 2, s[:first_try]
    assert_equal 50, s[:first_try_rate]
    assert_equal [ 2, 1 ], s.values_at(:approved, :rejected)
    assert_equal 67, s[:approval_rate]
  end

  test "no runs yet" do
    s = AgentRun.stats
    assert_nil s[:first_try_rate]
    assert_nil s[:approval_rate]
  end
end
