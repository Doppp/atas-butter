module Agent
  # The human step. Approving applies the proposal through its task, in a
  # transaction, so a proposal that no longer applies (e.g. the week was already
  # approved) fails cleanly and stays pending. Rejecting requires a reason, which
  # is logged on the proposal for the failures view and evals.
  module Decision
    Error = Class.new(StandardError)

    def self.approve!(proposal, by:)
      raise Error, "already #{proposal.status}" unless proposal.pending?
      ApplicationRecord.transaction do
        proposal.task_class.apply!(proposal, by:)
        proposal.update!(status: "approved", decided_by: by, decided_at: Time.current)
      end
      proposal
    rescue ArgumentError, ActiveRecord::RecordInvalid => e
      raise Error, e.message
    end

    def self.reject!(proposal, by:, reason:)
      raise Error, "already #{proposal.status}" unless proposal.pending?
      raise Error, "a reason is required to reject" if reason.to_s.strip.empty?
      ApplicationRecord.transaction do
        proposal.task_class.discard!(proposal)
        proposal.update!(status: "rejected", decided_by: by, decided_at: Time.current, rejection_reason: reason.strip)
      end
      proposal
    end
  end
end
