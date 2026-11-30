class EvalRunJob < ApplicationJob
  queue_as :agent

  def perform(eval_run_id)
    Evals::Suite.call(EvalRun.find(eval_run_id))
  end
end
