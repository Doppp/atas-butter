class Proposal < ApplicationRecord
  KINDS = %w[production_plan message anomaly_action].freeze
  STATUSES = %w[pending approved rejected superseded].freeze

  belongs_to :agent_run
  belongs_to :subject, polymorphic: true

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :rejection_reason, presence: true, if: -> { status == "rejected" }

  scope :pending, -> { where(status: "pending") }
  scope :decided, -> { where(status: %w[approved rejected]) }

  after_create_commit -> { broadcast_prepend_later_to "approvals", target: "proposals", partial: "approvals/proposal", locals: { proposal: self } }

  def pending? = status == "pending"
  def task_class = Agent::Runner.task_class(agent_run.task)
end
