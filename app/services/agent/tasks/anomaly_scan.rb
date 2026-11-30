module Agent
  module Tasks
    # Scans one production week for problems. The deterministic detectors are the
    # source of truth:
    #   - structural mistakes (malformed output, unknown kinds, order numbers that
    #     don't exist in this week) are errors and trigger a retry;
    #   - claims that don't hold up against the detectors are dropped and logged;
    #   - problems the agent missed are added from the detectors (safety net).
    # Each confirmed problem becomes an Anomaly with a proposed action.
    class AnomalyScan < Base
      ACTIONS = %w[cancel_order expire_order draft_payment_chaser review].freeze
      ACTION_LABELS = { "cancel_order" => "Cancel duplicate", "expire_order" => "Expire unpaid order",
                        "draft_payment_chaser" => "Chase payment", "review" => "Acknowledge" }.freeze

      def week = subject
      def friday = week.delivery_date
      def detectors = @detectors ||= Anomalies::Detectors.new(friday)

      def context
        orders = Order.for_delivery_date(friday).includes(:customer, :delivery_slot, :promo, line_items: [ :sku, :components ])
        {
          "delivery_date" => friday.iso8601, "now" => Time.current.iso8601,
          "orders" => orders.map do |o|
            { "number" => o.number, "customer" => "C#{o.customer_id}", "channel" => o.channel, "status" => o.status,
              "placed_at" => o.placed_at.iso8601, "payment_due" => o.payment_due_at&.iso8601, "fulfilment" => o.fulfilment,
              "slot" => o.delivery_slot_id, "postcode" => o.postcode, "promo" => o.promo_code,
              "promo_limit" => o.promo&.per_customer_limit,
              "items" => o.line_items.map { |li| [ li.sku.code, li.quantity, li.components.map { |c| [ c.sku.code, c.quantity ] } ] } }
          end,
          "slots" => Production::Demand.new(friday).slot_loads.map { |l| { "id" => l.slot.id, "label" => l.slot.label, "booked" => l.slabs.to_f, "capacity" => l.slot.capacity_slabs } }
        }
      end

      def prompt
        <<~PROMPT
          You review orders for Atas Butter's production run delivering #{friday.strftime('%A %-d %B %Y')}.
          Find: slots booked over capacity, duplicate orders (same customer, slot and items placed
          minutes apart), orders unpaid past their PayNow deadline, promo codes used more than their
          per-customer limit, unusually large quantities (20+ of one slab), and delivery postcodes
          that aren't 6-digit Singapore postcodes. Only cite order numbers from the context.
          Reply with JSON only:
          {"findings": [{"kind": "#{Anomaly::KINDS.join('|')}", "order_numbers": ["AT-..."], "reason": "...",
                         "suggested_action": "#{ACTIONS.join('|')}"}]}
        PROMPT
      end

      def validate(output)
        findings = output["findings"]
        return [ [ "findings must be a list" ], [] ] unless findings.is_a?(Array)
        known = Order.for_delivery_date(friday).pluck(:number).to_set
        errors = []
        findings.each_with_index do |f, i|
          errors << "finding #{i + 1}: unknown kind #{f['kind'].inspect}" unless Anomaly::KINDS.include?(f["kind"])
          unknown = Array(f["order_numbers"]) - known.to_a
          errors << "finding #{i + 1}: #{unknown.join(', ')} isn't an order in this week" if unknown.any?
          errors << "finding #{i + 1}: unknown action #{f['suggested_action'].inspect}" unless ACTIONS.include?(f["suggested_action"])
        end
        return [ errors, [] ] if errors.any?

        notes = []
        confirmed = findings.select do |f|
          ok = detectors.verify(f["kind"], f["order_numbers"])
          notes << "Rejected by rules: #{f['kind'].humanize.downcase} for #{Array(f['order_numbers']).join(', ')} (#{f['reason']})" unless ok
          ok
        end
        missed = detectors.findings.reject { |d| confirmed.any? { |f| f["kind"] == d.kind && (d.order_numbers & Array(f["order_numbers"])).any? } }
        missed.each { |d| notes << "Added by rules (agent missed): #{d.summary}" }
        @accepted = { agent: confirmed, rules: missed }
        [ [], notes ]
      end

      def fallback = { "findings" => [] }

      def propose!(run, _output, from_fallback:)
        validate(fallback) if from_fallback || @accepted.nil?
        by_agent = @accepted[:agent].map { |f| [ f, detectors.findings.find { |d| d.kind == f["kind"] && (d.order_numbers & Array(f["order_numbers"])).any? } ] }
        rows = by_agent.map { |f, d| [ d, "agent", f["reason"] ] } + @accepted[:rules].map { |d| [ d, "rules", nil ] }
        rows.uniq { |d, _, _| d.fingerprint }.filter_map do |d, source, reason|
          anomaly = Anomaly.find_or_initialize_by(fingerprint: d.fingerprint)
          next unless anomaly.new_record?
          anomaly.update!(kind: d.kind, severity: d.severity, subject: d.subject, delivery_date: friday, summary: d.summary,
                          detected_by: source, details: { "order_numbers" => d.order_numbers, "agent_reason" => reason })
          Proposal.create!(agent_run: run, kind: "anomaly_action", subject: anomaly, from_fallback:,
                           summary: "#{ACTION_LABELS.fetch(d.action)} · #{d.kind.humanize.downcase} (#{d.order_numbers.first(2).join(', ')}#{'…' if d.order_numbers.size > 2})",
                           payload: { "action" => d.action, "order_numbers" => d.order_numbers, "kind" => d.kind, "detected_by" => source })
        end
      end

      def self.apply!(proposal, by:)
        anomaly = proposal.subject
        numbers = Array(proposal.payload["order_numbers"])
        case proposal.payload["action"]
        when "cancel_order"
          Order.find_by!(number: numbers.last).update!(status: "cancelled")
          anomaly.update!(status: "resolved")
        when "expire_order"
          Order.find_by!(number: numbers.first).update!(status: "expired")
          anomaly.update!(status: "resolved")
        when "draft_payment_chaser"
          order = Order.find_by!(number: numbers.first)
          AgentRunJob.perform_later(Agent::Runner.enqueue(:customer_message, order, kind: "payment_chaser").id)
          anomaly.update!(status: "resolved", details: anomaly.details.merge("resolution" => "payment chaser drafted for approval"))
        else
          anomaly.update!(details: anomaly.details.merge("acknowledged_by" => by))
        end
      end

      def self.discard!(proposal) = proposal.subject.update!(status: "dismissed")
    end
  end
end
