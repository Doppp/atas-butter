class EvalRun < ApplicationRecord
  validates :status, inclusion: { in: %w[running finished failed] }
  after_update_commit -> { broadcast_replace_later_to "evals", target: "eval_results", partial: "evals/results", locals: { eval_run: self } }
end
