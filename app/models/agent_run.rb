class AgentRun < ApplicationRecord
  TASKS = %w[production_plan customer_message anomaly_scan].freeze
  STATUSES = %w[queued running succeeded fallback failed].freeze

  belongs_to :subject, polymorphic: true, optional: true
  has_many :proposals, dependent: :destroy

  validates :task, inclusion: { in: TASKS }
  validates :status, inclusion: { in: STATUSES }

  scope :live, -> { where(purpose: "live") }
  scope :needing_attention, -> { where(status: %w[failed fallback]) }
  scope :recent, -> { order(created_at: :desc) }

  # Live status updates for the runs log and the run page. Rendered in a background
  # job (_later) so a view problem can never fail an agent run.
  after_update_commit -> { broadcast_replace_later_to "agent_runs", target: ActionView::RecordIdentifier.dom_id(self, :row), partial: "agent_runs/row", locals: { run: self } }
  after_update_commit -> { broadcast_replace_later_to self, target: ActionView::RecordIdentifier.dom_id(self, :status), partial: "agent_runs/status_card", locals: { run: self } }

  # Headline agent measures (live runs only; eval runs and unfinished runs excluded).
  #   first_try_rate  share of finished runs whose FIRST answer passed every rule.
  #                   This is the agent's own quality, before any retry or fallback.
  #   approval_rate   share of the agent's decided proposals that a person approved
  #                   (approved ÷ approved + rejected; superseded and pending don't count).
  #                   This shows whether valid answers were also useful.
  # "Succeeded" (valid after up to 3 tries) is kept but not shown as a headline:
  # with retries and a rules fallback it is close to 100% by design.
  def self.stats(scope = live)
    finished = scope.where(status: %w[succeeded fallback failed]).to_a
    first_try = finished.count(&:first_try?)
    decided = Proposal.joins(:agent_run).merge(scope).where(status: %w[approved rejected]).group(:status).count
    approved, rejected = decided.fetch("approved", 0), decided.fetch("rejected", 0)
    pct = ->(n, d) { d.zero? ? nil : (100.0 * n / d).round }
    {
      total: finished.size, first_try:, first_try_rate: pct.(first_try, finished.size),
      succeeded: finished.count { |r| r.status == "succeeded" }, fallback: finished.count { |r| r.status == "fallback" },
      failed: finished.count { |r| r.status == "failed" },
      approved:, rejected:, approval_rate: pct.(approved, approved + rejected),
      avg_latency_ms: finished.any? ? (finished.sum { |r| r.latency_ms.to_i } / finished.size) : nil
    }
  end

  def finished? = %w[succeeded fallback failed].include?(status)
  def first_try? = status == "succeeded" && attempts.size == 1
  def retried? = attempts.size > 1
  def injected_faults = attempts.filter_map { |a| a["fault"] }
  def task_label = task.humanize
end
