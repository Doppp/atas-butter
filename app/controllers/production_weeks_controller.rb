class ProductionWeeksController < ApplicationController
  before_action :set_week, only: %i[show approve reopen]

  # This week's run (in production Mon–Thu, delivering Friday).
  def index
    redirect_to production_week_path(Production::Calendar.current_delivery_date.iso8601)
  end

  def show
    # Draft plans are computed live from current orders; approved plans show their frozen snapshot.
    @plan = @week.draft? ? Production::Planner.new(@week.delivery_date, week: (@week if @week.persisted?)).call.as_json : @week.plan
  end

  def approve
    @week.approve!(by: "Ops (demo user)")
    redirect_to production_week_path(@week.delivery_date.iso8601), notice: "Production plan for #{@week.delivery_date.strftime('%-d %b')} approved. Leftover butter is carried forward."
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    redirect_to production_week_path(@week.delivery_date.iso8601), alert: e.message
  end

  def reopen
    @week.reopen!
    redirect_to production_week_path(@week.delivery_date.iso8601), notice: "Plan reopened as a draft. Its butter stock moves were reversed."
  rescue ArgumentError => e
    redirect_to production_week_path(@week.delivery_date.iso8601), alert: e.message
  end

  private

  def set_week
    date = Date.iso8601(params[:delivery_date])
    friday = Production::Calendar.delivery_friday_for(date)
    return redirect_to(production_week_path(friday.iso8601)) if friday != date
    @week = ProductionWeek.for(friday)
  rescue Date::Error
    redirect_to production_weeks_path, alert: "That isn't a valid date."
  end
end
