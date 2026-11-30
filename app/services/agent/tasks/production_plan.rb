module Agent
  module Tasks
    # Drafts the weekly production plan. The agent may add a small buffer to
    # trending 50 g flavours (for late additions and walk-ins). The rules then
    # recompute churns and capacity from the proposed quantities, so the plan that
    # gets approved is always the Planner's own numbers.
    class ProductionPlan < Base
      MAX_BUFFER_PCT = 10

      def week = subject
      def friday = week.delivery_date

      def base_plan = @base_plan ||= Production::Planner.new(friday, week: (week if week.persisted?)).call

      def context
        settings = Production::Settings.current
        {
          "delivery_date" => friday.iso8601, "week_status" => week.status,
          "demand" => base_plan.lines.map { |l| { "sku" => l.sku.code, "flavour" => l.sku.flavour.name, "size_g" => l.sku.size_g, "ordered" => l.quantity } },
          "history" => history,
          "capacity" => { "raw_butter_per_churn_g" => settings.raw_butter_per_churn_g.to_i, "max_churns_per_week" => settings.max_churns_per_week,
                          "stock_available_g" => base_plan.stock.sum { |s| s[:available_g] }.to_f.round },
          "rules" => { "max_buffer_pct" => MAX_BUFFER_PCT }
        }
      end

      def prompt
        <<~PROMPT
          You are the production planner for Atas Butter, a small cultured-butter maker.
          Fermentation starts Monday; deliveries and pickups are Friday #{friday.strftime('%-d %B %Y')}.
          Using `demand` (slabs already ordered per SKU) and `history` (ordered per SKU in the last
          four weeks), propose how many slabs of each SKU to make. You may add a buffer of up to
          #{MAX_BUFFER_PCT}% of the ordered quantity for flavours that are trending up, to cover
          late additions and walk-ins. Never make fewer slabs than ordered. Report the churns per
          base (salted / unsalted) your quantities need at #{context.dig('capacity', 'raw_butter_per_churn_g')} g per churn,
          within #{context.dig('capacity', 'max_churns_per_week')} churns a week.
          Reply with JSON only:
          {"delivery_date": "YYYY-MM-DD",
           "production": [{"sku": "KB-50", "ordered": 0, "buffer": 0, "make": 0, "reason": "..."}],
           "churns": {"salted": 0, "unsalted": 0},
           "summary": "one or two sentences for the ops team"}
        PROMPT
      end

      def validate(output)
        errors = []
        errors << "delivery_date must be #{friday.iso8601}" unless output["delivery_date"] == friday.iso8601
        errors << "this week is #{week.status}; only draft plans can be proposed" unless week.draft?
        rows = output["production"]
        return [ errors << "production must be a list", [] ] unless rows.is_a?(Array)

        demand = base_plan.lines.to_h { |l| [ l.sku.code, l.quantity ] }
        slabs = Sku.slabs.index_by(&:code)
        buffer = {}
        rows.each do |r|
          code = r["sku"].to_s
          next errors << "unknown or non-slab SKU #{code.inspect}" unless slabs[code]
          ordered, buf, make = r.values_at("ordered", "buffer", "make").map { |v| Integer(v, exception: false) }
          next errors << "#{code}: ordered/buffer/make must be whole numbers" if [ ordered, buf, make ].any?(&:nil?)
          errors << "#{code}: ordered is #{demand.fetch(code, 0)}, not #{ordered}" if ordered != demand.fetch(code, 0)
          errors << "#{code}: make (#{make}) must equal ordered + buffer (#{ordered + buf})" if make != ordered + buf
          errors << "#{code}: make (#{make}) is fewer than the #{demand.fetch(code, 0)} ordered" if make < demand.fetch(code, 0)
          errors << "#{code}: buffer can't be negative" if buf.negative?
          limit = [ (demand.fetch(code, 0) * MAX_BUFFER_PCT / 100.0).ceil, 1 ].max
          errors << "#{code}: buffer #{buf} exceeds #{MAX_BUFFER_PCT}% of ordered (max #{limit})" if buf > limit
          buffer[code] = buf if buf.positive?
        end
        missing = demand.keys - rows.map { |r| r["sku"].to_s }
        errors << "missing ordered SKUs: #{missing.join(', ')}" if missing.any?
        return [ errors, [] ] if errors.any?

        # Recompute with the rules and compare the agent's arithmetic.
        plan = Production::Planner.new(friday, week: (week if week.persisted?), buffer:).call
        claimed = output["churns"].is_a?(Hash) ? output["churns"] : {}
        plan.batches.each do |b|
          if Integer(claimed[b[:base]], exception: false) != b[:churns]
            errors << "#{b[:base]} churns: rules give #{b[:churns]}, proposal says #{claimed[b[:base]].inspect}"
          end
        end
        if plan.warning_codes.include?("over_churn_capacity")
          errors << "needs #{plan.totals[:churns]} churns, over the weekly maximum of #{Production::Settings.current.max_churns_per_week}"
        end
        notes = buffer.map { |code, q| "Buffer +#{q} #{code}" }
        [ errors, notes ]
      end

      def fallback
        {
          "delivery_date" => friday.iso8601,
          "production" => base_plan.lines.map { |l| { "sku" => l.sku.code, "ordered" => l.quantity, "buffer" => 0, "make" => l.quantity, "reason" => "orders only" } },
          "churns" => base_plan.batches.to_h { |b| [ b[:base], b[:churns] ] },
          "summary" => "Rules-only plan: make exactly what was ordered."
        }
      end

      def propose!(run, output, from_fallback:)
        Proposal.where(kind: "production_plan", subject: week, status: "pending").update_all(status: "superseded")
        buffer = output["production"].to_h { |r| [ r["sku"], r["buffer"].to_i ] }.select { |_, q| q.positive? }
        made = output["production"].sum { |r| r["make"].to_i }
        churns = output["churns"].values.sum(&:to_i)
        week.save! if week.new_record?
        [ Proposal.create!(agent_run: run, kind: "production_plan", subject: week, from_fallback:,
                           summary: "Make #{made} slabs#{" (+#{buffer.values.sum} buffer)" if buffer.any?} in #{churns} churns for #{friday.strftime('%a %-d %b')}",
                           payload: output.merge("buffer" => buffer)) ]
      end

      def self.apply!(proposal, by:)
        proposal.subject.approve!(by:, buffer: proposal.payload["buffer"] || {})
      end

      private

      # Ordered quantity per SKU over the previous four runs (oldest first).
      def history
        weeks = (1..4).map { |i| friday - (7 * i) }.reverse
        weeks.each_with_object(Hash.new { |h, k| h[k] = [] }) do |f, acc|
          slabs = Production::Demand.new(f, count_pending: false).slabs.to_h { |s, q| [ s.code, q ] }
          base_plan.lines.each { |l| acc[l.sku.code] << slabs.fetch(l.sku.code, 0) }
        end
      end
    end
  end
end
