class AgentRunsController < ApplicationController
  include Paginated

  def index
    scope = AgentRun.live.recent.includes(:subject)
    scope = scope.where(task: params[:task]) if AgentRun::TASKS.include?(params[:task])
    scope = scope.where(status: params[:status]) if AgentRun::STATUSES.include?(params[:status])
    @page = paginate(scope)
    @stats = AgentRunsController.stats
  end

  def failures
    @runs = AgentRun.live.needing_attention.recent.includes(:subject).limit(50)
    @retried = AgentRun.live.recent.where(status: "succeeded").select(&:retried?).first(20)
    @rejected = Proposal.where(status: "rejected").order(decided_at: :desc).includes(:agent_run, :subject).limit(30)
  end

  def show
    @run = AgentRun.includes(:proposals).find(params[:id])
  end

  # Starts a run in the background and streams its status into the page that asked.
  def create
    subject, options = subject_and_options
    run = Agent::Batch.queue(params[:task], subject, **options)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [ turbo_stream.update("agent_panel", partial: "agent_runs/panel", locals: { run: }),
                               helpers.toast_stream("#{run.task_label} started. Results stream in as the agent works.") ]
      end
      format.html { redirect_to agent_run_path(run) }
    end
  rescue ArgumentError, ActiveRecord::RecordNotFound, KeyError => e
    redirect_back_or_to agent_runs_path, alert: "Couldn't start the agent: #{e.message}"
  end

  def self.stats(scope = AgentRun.live)
    finished = scope.where(status: %w[succeeded fallback failed])
    total = finished.count
    first_try = finished.where(status: "succeeded").select(&:first_try?).size
    {
      total:, succeeded: finished.where(status: "succeeded").count, fallback: finished.where(status: "fallback").count,
      failed: finished.where(status: "failed").count,
      success_rate: total.zero? ? nil : (100.0 * finished.where(status: "succeeded").count / total).round,
      first_try_rate: total.zero? ? nil : (100.0 * first_try / total).round,
      avg_latency_ms: finished.average(:latency_ms)&.round
    }
  end

  private

  def subject_and_options
    case params[:task]
    when "production_plan", "anomaly_scan" then [ ProductionWeek.for(Date.iso8601(params.require(:week))).tap { |w| w.save! if w.new_record? }, {} ]
    when "customer_message"
      opts = { kind: params.require(:kind) }
      opts[:in_reply_to_id] = params[:in_reply_to_id].to_i if params[:in_reply_to_id].present?
      [ Order.find(params.require(:order_id)), opts ]
    else raise ArgumentError, "unknown task"
    end
  end
end
