class ProposalsController < ApplicationController
  before_action :set_proposal

  def approve
    Agent::Decision.approve!(@proposal, by: "Ops (demo user)")
    respond(@proposal, "Approved: #{@proposal.summary}")
  rescue Agent::Decision::Error => e
    respond(@proposal, "Couldn't approve: #{e.message}", type: :alert)
  end

  def reject
    Agent::Decision.reject!(@proposal, by: "Ops (demo user)", reason: params[:reason])
    respond(@proposal, "Rejected and logged: #{@proposal.summary}")
  rescue Agent::Decision::Error => e
    respond(@proposal, "Couldn't reject: #{e.message}", type: :alert)
  end

  private

  def set_proposal = @proposal = Proposal.find(params[:id])

  # Replace only this proposal's card; everything else on the page stays put.
  def respond(proposal, message, type: :notice)
    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: [ turbo_stream.replace(helpers.dom_id(proposal), partial: "approvals/proposal", locals: { proposal: proposal.reload }),
                               turbo_stream.replace("nav_count_approvals", partial: "layouts/nav_count", locals: { count: Proposal.pending.count }),
                               helpers.toast_stream(message, type:) ]
      end
      format.html { redirect_back_or_to approvals_path, (type == :alert ? :alert : :notice) => message }
    end
  end
end
