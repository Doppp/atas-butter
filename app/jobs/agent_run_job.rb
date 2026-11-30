# Runs an agent task in the background. Simulated latency happens here, and the
# AgentRun broadcasts its status over Turbo Streams as it changes.
class AgentRunJob < ApplicationJob
  queue_as :agent

  def perform(run_id)
    run = AgentRun.find(run_id)
    return unless run.status == "queued"
    Agent::Runner.new.perform(run)
  end
end
