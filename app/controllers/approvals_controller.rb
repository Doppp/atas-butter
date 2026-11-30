class ApprovalsController < ApplicationController
  def index
    @proposals = Proposal.pending.includes(:agent_run, :subject).order(created_at: :desc)
    @recent = Proposal.decided.includes(:subject).order(decided_at: :desc).limit(8)
  end
end
