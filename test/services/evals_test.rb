require "test_helper"

# The eval set is part of CI: every case must pass and every injected fault be caught.
class EvalsTest < ActiveSupport::TestCase
  test "all eval cases pass against the rules" do
    run = Evals::Suite.call
    failed = run.results.reject { |r| r["pass"] }.map { |r| "#{r['id']}: #{r['actual'] || r['error']}" }
    assert_empty failed
    assert_equal 27, run.summary["total"]
    assert_equal run.summary["faults_injected"], run.summary["faults_caught"]
  end

  test "evals leave existing data untouched" do
    create_order(items: { "KB-50" => 1 })
    assert_no_difference(-> { Order.count }) { Evals::Suite.call }
  end
end
