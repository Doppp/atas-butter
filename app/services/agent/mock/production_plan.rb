module Agent
  module Mock
    # What a model might answer to the production-plan prompt.
    class ProductionPlan
      FAULTS = %i[malformed over_capacity under_production wrong_churns unknown_sku].freeze

      def initialize(context, rng)
        @c = context
        @rng = rng
      end

      def generate(fault: nil)
        rows = @c["demand"].map { |d| row(d) }
        buffer = rows.to_h { |r| [ r["sku"], r["buffer"] ] }.select { |_, q| q.positive? }
        churns = churns_for(buffer)

        case fault
        when :over_capacity
          big = rows.max_by { |r| r["ordered"] } || { "sku" => "KB-50", "ordered" => 0 }
          extra = (@c.dig("capacity", "max_churns_per_week") + 2) * @c.dig("capacity", "raw_butter_per_churn_g") / 37
          big.merge!("buffer" => extra, "make" => big["ordered"] + extra, "reason" => "Holiday demand could spike; make plenty.")
          churns = { "salted" => churns["salted"], "unsalted" => @c.dig("capacity", "max_churns_per_week") + 2 }
        when :under_production
          r = rows.max_by { |x| x["ordered"] }
          r&.merge!("buffer" => 0, "make" => [ r["ordered"] - 2, 0 ].max, "reason" => "Two slabs short; last week's cancellations should cover it.")
        when :wrong_churns
          churns = churns.merge("salted" => churns["salted"] + 1)
        when :unknown_sku
          rows << { "sku" => "TR-50", "ordered" => 0, "buffer" => 4, "make" => 4, "reason" => "Trial a truffle flavour." }
        end

        body = {
          "delivery_date" => @c["delivery_date"], "production" => rows, "churns" => churns,
          "summary" => summary(buffer, churns)
        }.to_json
        fault == :malformed ? "Here is the plan:\n#{body[0, (body.length * 0.6).to_i]}" : body
      end

      private

      def row(d)
        hist = Array(@c.dig("history", d["sku"]))
        trending = d["size_g"] == 50 && d["ordered"] >= 10 && hist.size >= 2 && hist.last.to_i > hist.first.to_i
        pct = trending ? (@rng.rand < 0.5 ? 0.05 : 0.08) : 0
        buffer = (d["ordered"] * pct).ceil
        reason = trending ? "#{d['flavour']} ordered #{hist.join(' → ')} over the last weeks; +#{buffer} for late adds and walk-ins." : "Make to order."
        { "sku" => d["sku"], "ordered" => d["ordered"], "buffer" => buffer, "make" => d["ordered"] + buffer, "reason" => reason }
      end

      # The "model" does the churn arithmetic; with no fault it gets it right.
      def churns_for(buffer)
        plan = Production::Planner.new(Date.iso8601(@c["delivery_date"]), buffer:).call
        plan.batches.to_h { |b| [ b[:base], b[:churns] ] }
      end

      def summary(buffer, churns)
        extra = buffer.any? ? "a small buffer on #{buffer.keys.join(', ')}" : "no buffer"
        "#{churns.values.sum} churns (#{churns['salted']} salted, #{churns['unsalted']} unsalted) with #{extra}."
      end
    end
  end
end
