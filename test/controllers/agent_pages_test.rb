require "test_helper"

class AgentPagesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    travel_to Time.zone.parse("2026-12-03 09:00")
    @order = create_order(items: { "KB-50" => 30 })
    @week = ProductionWeek.for(FRIDAY).tap(&:save!)
    Agent::Runner.new(provider: Agent::MockProvider.new(script: [ nil ])).run(:anomaly_scan, @week)
    @proposal = Proposal.pending.first
  end

  test "approvals queue lists pending proposals; approve replaces only that card and updates the count" do
    get approvals_path
    assert_select "article[data-pending=true]", Proposal.pending.count
    post approve_proposal_path(@proposal), as: :turbo_stream
    assert_equal "approved", @proposal.reload.status
    assert_match(/target="#{ActionView::RecordIdentifier.dom_id(@proposal)}"/, response.body)
    assert_match(/target="nav_count_approvals"/, response.body)
  end

  test "rejecting without a reason is refused with a toast" do
    post reject_proposal_path(@proposal), params: { reason: "" }, as: :turbo_stream
    assert @proposal.reload.pending?
    assert_match(/reason is required/, response.body)
  end

  test "starting a run queues it and streams its status into the page" do
    assert_enqueued_with(job: AgentRunJob) do
      post agent_runs_path(task: "production_plan", week: FRIDAY.iso8601), as: :turbo_stream
    end
    assert_match(/turbo-stream action="update" target="agent_panel"/, response.body)
    assert_match(/turbo-cable-stream-source/, response.body)
  end

  test "runs log, run detail and failures pages" do
    run = AgentRun.last
    get agent_runs_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(run, :row)}"
    get agent_run_path(run)
    assert_select "h2", "Attempts"
    get failures_agent_runs_path
    assert_response :success
  end

  test "messages and anomalies pages" do
    get messages_path(tab: "inbox")
    assert_response :success
    get anomalies_path
    assert_select "li", /36|30 × Kombu/
    post draft_reminders_messages_path
    assert_redirected_to messages_path(tab: "drafts")
  end

  test "evals page and background run" do
    get evals_path
    assert_response :success
    assert_enqueued_with(job: EvalRunJob) { post evals_path, as: :turbo_stream }
    assert_match(/target="eval_results"/, response.body)
  end
end
