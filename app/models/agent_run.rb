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

  def finished? = %w[succeeded fallback failed].include?(status)
  def first_try? = status == "succeeded" && attempts.size == 1
  def retried? = attempts.size > 1
  def injected_faults = attempts.filter_map { |a| a["fault"] }
  def task_label = task.humanize
end
