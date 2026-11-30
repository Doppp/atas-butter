class MessagesController < ApplicationController
  include Paginated
  TABS = { "outbox" => { direction: "outbound", status: %w[sent] }, "drafts" => { direction: "outbound", status: %w[draft] },
           "inbox" => { direction: "inbound" }, "rejected" => { direction: "outbound", status: %w[rejected] } }.freeze

  def index
    @tab = TABS.key?(params[:tab]) ? params[:tab] : "outbox"
    @page = paginate(Message.where(TABS[@tab]).includes(:replies, order: :customer).order(created_at: :desc), per: 20)
    @counts = TABS.transform_values { |w| Message.where(w).count }
    @friday = Production::Calendar.next_open_delivery_date
  end

  def show
    @message = Message.includes(order: :customer).find(params[:id])
    @proposal = Proposal.find_by(subject: @message)
  end

  def draft_reminders
    runs = Agent::Batch.reminders(Production::Calendar.current_delivery_date)
    redirect_to messages_path(tab: "drafts"), notice: runs.any? ? "Drafting #{runs.size} reminders in the background. They'll appear in Approvals." : "Every paid order this week already has a reminder."
  end

  def chase_payments
    runs = Agent::Batch.payment_chasers
    redirect_to messages_path(tab: "drafts"), notice: runs.any? ? "Drafting #{runs.size} payment chasers in the background." : "No overdue unpaid orders without a chaser."
  end
end
