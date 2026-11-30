class DashboardController < ApplicationController
  def show
    @friday = Production::Calendar.current_delivery_date
    @next_open = Production::Calendar.next_open_delivery_date
    week_orders = Order.for_delivery_date(@friday)
    @orders_this_week = week_orders.where.not(status: %w[cancelled expired refunded]).count
    @revenue_this_week = week_orders.where(status: "paid").sum(:total_cents)
    @next_orders = Order.for_delivery_date(@next_open).where.not(status: %w[cancelled expired refunded]).count if @next_open != @friday

    @plan = current_plan(@friday)
    @slot_usage = @plan["slots"].map { |s| [ s["label"].split(" · ").last, s["slabs"].to_f, s["capacity"].to_i ] }
    @flavour_mix = @plan["flavours"].map { |f| [ f["name"], f["packs"].sum { |size, q| q.to_i * size.to_i / 50.0 } ] }.sort_by { |_, v| -v }

    weeks = (0..8).map { |i| @friday - (7 * (8 - i)) }
    paid = Order.joins(:delivery_slot).where(status: "paid").group("delivery_slots.date").sum(:total_cents)
    @weekly_revenue = weeks.map { |f| [ f, Production::Calendar.slot_dates_for(f).sum { |d| paid.fetch(d, 0) } ] }

    @pending = Proposal.pending.count
    @agent = AgentRunsController.stats
    @attention = attention_items
    @recent_runs = AgentRun.live.recent.includes(:subject).limit(5)
  end

  private

  def current_plan(friday)
    week = ProductionWeek.find_by(delivery_date: friday)
    week && !week.draft? ? week.plan : Production::Planner.new(friday, week:).call.as_json
  end

  def attention_items
    items = []
    [ @friday, @next_open ].uniq.each do |f|
      plan = f == @friday ? @plan : current_plan(f)
      plan["warnings"].reject { |w| w["severity"] == "info" }.each do |w|
        items << { severity: w["severity"], text: w["message"], path: helpers.production_week_path(f.iso8601), label: "Fri #{f.strftime('%-d %b')}" }
      end
    end
    open = Anomaly.open.count
    items << { severity: "medium", text: "#{helpers.pluralize(open, 'open anomaly')} from the agent's scans.", path: helpers.anomalies_path, label: "Anomalies" } if open.positive?
    bad = AgentRun.live.needing_attention.where(created_at: 7.days.ago..).count
    items << { severity: "medium", text: "#{helpers.pluralize(bad, 'agent run')} fell back to the rules or failed this week.", path: helpers.failures_agent_runs_path, label: "Agent" } if bad.positive?
    items.sort_by { |i| { "high" => 0, "medium" => 1 }.fetch(i[:severity], 2) }
  end
end
