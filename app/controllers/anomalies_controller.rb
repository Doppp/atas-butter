class AnomaliesController < ApplicationController
  def index
    @status = Anomaly::STATUSES.include?(params[:status]) ? params[:status] : "open"
    @anomalies = Anomaly.where(status: @status).order(created_at: :desc)
    @counts = Anomaly.group(:status).count
    @pending = Proposal.pending.where(subject_type: "Anomaly").index_by(&:subject_id)
    @week = Production::Calendar.next_open_delivery_date
  end

  def resolve
    anomaly = Anomaly.find(params[:id])
    anomaly.update!(status: "resolved")
    redirect_to anomalies_path, notice: "Marked resolved."
  end
end
