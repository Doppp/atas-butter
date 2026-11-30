class EvalsController < ApplicationController
  def index
    @eval_run = EvalRun.order(created_at: :desc).first
    @history = EvalRun.where(status: "finished").order(created_at: :desc).limit(10)
  end

  def create
    eval_run = EvalRun.create!(started_at: Time.current)
    EvalRunJob.perform_later(eval_run.id)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [ turbo_stream.replace("eval_results", partial: "evals/results", locals: { eval_run: }),
                               helpers.toast_stream("Running #{Evals::Cases.all.size} eval cases…") ]
      end
      format.html { redirect_to evals_path }
    end
  end
end
