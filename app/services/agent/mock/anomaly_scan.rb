module Agent
  module Mock
    # A model's attempt at the anomaly review: decent heuristics over the context,
    # with the mistakes models make (hallucinated orders, false positives, misses).
    class AnomalyScan
      FAULTS = %i[malformed hallucinated_order false_positive miss wrong_kind].freeze

      def initialize(context, rng)
        @c = context
        @rng = rng
      end

      def generate(fault: nil)
        findings = detect
        case fault
        when :hallucinated_order
          findings << { "kind" => "duplicate_order", "order_numbers" => [ "AT-9999", findings.dig(0, "order_numbers", 0) || "AT-9998" ].compact,
                        "reason" => "Looks like a repeat of an earlier order.", "suggested_action" => "cancel_order" }
        when :false_positive
          normal = @c["orders"].find { |o| o["items"].all? { |_, q, _| q.to_i <= 3 } }
          findings << { "kind" => "unusual_quantity", "order_numbers" => [ normal["number"] ], "reason" => "Bigger basket than this customer usually orders.", "suggested_action" => "review" } if normal
        when :miss then findings.shift
        when :wrong_kind then findings.first&.merge!("kind" => "promo_misuse")
        end
        json = { "findings" => findings }.to_json
        fault == :malformed ? json[0, json.length / 2] : json
      end

      private

      def live = @c["orders"].reject { |o| %w[cancelled expired refunded].include?(o["status"]) }

      def detect
        out = []
        @c["slots"].each do |s|
          next unless s["booked"] > s["capacity"]
          nums = live.select { |o| o["slot"] == s["id"] }.map { |o| o["number"] }
          out << f("over_capacity", nums, "#{s['label']} is booked to #{s['booked'].round(1)} of #{s['capacity']}.", "review")
        end
        live.group_by { |o| [ o["customer"], o["slot"], o["items"].sort ] }.each_value do |os|
          os.sort_by { |o| o["placed_at"] }.each_cons(2) do |a, b|
            gap = (Time.iso8601(b["placed_at"]) - Time.iso8601(a["placed_at"])) / 60
            out << f("duplicate_order", [ a["number"], b["number"] ], "Same items and slot #{gap.round} minutes apart.", "cancel_order") if gap <= 30
          end
        end
        now = Time.iso8601(@c["now"])
        live.select { |o| o["status"] == "pending_payment" && o["payment_due"] && Time.iso8601(o["payment_due"]) < now }.each do |o|
          out << f("unpaid_past_deadline", [ o["number"] ], "Payment was due #{Time.iso8601(o['payment_due']).strftime('%-d %b')}.", "draft_payment_chaser")
        end
        live.select { |o| o["promo_limit"] }.group_by { |o| [ o["customer"], o["promo"] ] }.each_value do |os|
          out << f("promo_misuse", os.map { |o| o["number"] }, "#{os.first['promo']} used #{os.size}× by one customer.", "review") if os.size > os.first["promo_limit"]
        end
        live.reject { |o| o["channel"] == "b2b" }.each do |o|
          big = o["items"].select { |code, q, _| q.to_i >= 20 && code.match?(/-\d+\z/) }
          out << f("unusual_quantity", [ o["number"] ], "#{big.map { |c, q, _| "#{q} × #{c}" }.join(', ')} is far above the usual 1–4.", "review") if big.any?
        end
        live.select { |o| o["fulfilment"] == "delivery" && !o["postcode"].to_s.match?(/\A\d{6}\z/) }.each do |o|
          out << f("postcode_mismatch", [ o["number"] ], "Postcode #{o['postcode'].inspect} can't be a Singapore address.", "review")
        end
        out
      end

      def f(kind, numbers, reason, action) = { "kind" => kind, "order_numbers" => numbers, "reason" => reason, "suggested_action" => action }
    end
  end
end
