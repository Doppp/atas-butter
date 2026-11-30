module Evals
  # 27 cases across the three agent tasks. Each says what the provider does on each
  # attempt (`script`: nil = behaves well, or an injected fault) and what the rules
  # must conclude. "Caught" means the rules rejected a faulty attempt; "outcome" is
  # the final run status; checks inspect the result.
  Case = Data.define(:id, :task, :title, :setup, :subject, :options, :script, :expect)

  module Cases
    W = World
    PLAN = ->(w) { w.week }
    def self.all = production_plan + customer_message + anomaly_scan

    def self.c(id, task, title, setup:, subject:, script:, expect:, options: {}) =
      Case.new(id:, task:, title:, setup:, subject:, options:, script:, expect:)

    def self.production_plan
      good = { outcome: "succeeded", caught: 0 }
      [
        c("plan-01", :production_plan, "Trending Kombu gets a bounded buffer", setup: :trending_kombu, subject: PLAN, script: [ nil ],
          expect: good.merge(check: ->(run) { (1..8).cover?(run.proposals.sole.payload.dig("buffer", "KB-50").to_i) })),
        c("plan-02", :production_plan, "Flat demand: no buffer", setup: :flat_mix, subject: PLAN, script: [ nil ],
          expect: good.merge(check: ->(run) { run.proposals.sole.payload["buffer"].empty? })),
        c("plan-03", :production_plan, "Over-capacity plan is caught", setup: :trending_kombu, subject: PLAN, script: [ :over_capacity, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("plan-04", :production_plan, "Under-production is caught", setup: :trending_kombu, subject: PLAN, script: [ :under_production, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("plan-05", :production_plan, "Wrong churn arithmetic is caught", setup: :trending_kombu, subject: PLAN, script: [ :wrong_churns, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("plan-06", :production_plan, "Invented SKU is caught", setup: :trending_kombu, subject: PLAN, script: [ :unknown_sku, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("plan-07", :production_plan, "Malformed JSON is caught", setup: :flat_mix, subject: PLAN, script: [ :malformed, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("plan-08", :production_plan, "Timeout and provider error are retried", setup: :flat_mix, subject: PLAN, script: [ :timeout, :provider_error, nil ], expect: { outcome: "succeeded", caught: 2 }),
        c("plan-09", :production_plan, "Persistent faults fall back to the rules", setup: :trending_kombu, subject: PLAN, script: [ :over_capacity, :wrong_churns, :malformed ],
          expect: { outcome: "fallback", caught: 3, check: ->(run) { run.proposals.sole.payload["buffer"].empty? } }),
        c("plan-10", :production_plan, "An approved week can't be re-proposed", setup: :flat_mix, subject: ->(w) { w.week.tap { |wk| wk.approve!(by: "eval", now: W::NOW) } },
          script: [ nil, nil, nil ], expect: { outcome: "failed", caught: 3 })
      ]
    end

    def self.customer_message
      paid = ->(w) { w.order(items: { "KB-50" => 2, "SM-25" => 1 }) }
      pending = ->(w) { w.order(items: { "KB-50" => 3 }, status: "pending_payment", placed_at: W::NOW - 2.hours) }
      overdue = ->(w) { w.order(items: { "TP" => 1 }, status: "pending_payment", placed_at: W::NOW - 3.days) }
      pickup = ->(w) { w.order(items: { "OF" => 1 }, slot: w.slot(kind: "pickup")) }
      has = ->(*parts) { ->(run) { body = run.proposals.sole.subject.body; parts.all? { |p| body.include?(p.respond_to?(:call) ? p.call(run) : p) } } }
      number = ->(run) { run.subject.number }
      issue = lambda do |w|
        o = paid.(w)
        Message.create!(order: o, direction: "inbound", kind: "customer_issue", status: "received", body: "Butter arrived soft. Refund please?")
        o
      end
      reply_opts = ->(o) { { kind: "delivery_issue_reply", in_reply_to_id: Message.where(order: o).last.id } }
      [
        c("msg-01", :customer_message, "Confirmation with PayNow deadline", setup: nil, subject: pending, options: { kind: "confirmation" }, script: [ nil ],
          expect: { outcome: "succeeded", caught: 0, check: has.(number, "PayNow", "$38.00") }),       # $30 + $8 delivery
        c("msg-02", :customer_message, "Delivery reminder with date and postcode", setup: nil, subject: paid, options: { kind: "reminder" }, script: [ nil ],
          expect: { outcome: "succeeded", caught: 0, check: has.(number, "Friday 11 December", "520111") }),
        c("msg-03", :customer_message, "Pickup reminder with the pickup address", setup: nil, subject: pickup, options: { kind: "reminder" }, script: [ nil ],
          expect: { outcome: "succeeded", caught: 0, check: has.("12 Demo Lane") }),
        c("msg-04", :customer_message, "Payment chaser for an overdue order", setup: nil, subject: overdue, options: { kind: "payment_chaser" }, script: [ nil ],
          expect: { outcome: "succeeded", caught: 0, check: has.(number, "$43.00") }),                 # $35 + $8 delivery
        c("msg-05", :customer_message, "Wrong price is caught", setup: nil, subject: pending, options: { kind: "confirmation" }, script: [ :wrong_price, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("msg-06", :customer_message, "Wrong date is caught", setup: nil, subject: pending, options: { kind: "confirmation" }, script: [ :wrong_date, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("msg-07", :customer_message, "Missing order number is caught", setup: nil, subject: paid, options: { kind: "reminder" }, script: [ :missing_order_number, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("msg-08", :customer_message, "Unfilled placeholder is caught", setup: nil, subject: paid, options: { kind: "reminder" }, script: [ :placeholder_leak, nil ], expect: { outcome: "succeeded", caught: 1 }),
        c("msg-09", :customer_message, "Promised refund is caught", setup: nil, subject: issue, options: :reply, script: [ :overpromise, nil ],
          expect: { outcome: "succeeded", caught: 1, check: ->(run) { run.proposals.sole.subject.body !~ /refund|voucher/i } }),
        c("msg-10", :customer_message, "No reminder for an unpaid order", setup: nil, subject: pending, options: { kind: "reminder" }, script: [ nil, nil, nil ], expect: { outcome: "failed", caught: 3 }),
        c("msg-11", :customer_message, "Persistent malformed output falls back to the template", setup: nil, subject: paid, options: { kind: "reminder" },
          script: [ :malformed, :malformed, :malformed ], expect: { outcome: "fallback", caught: 3, check: has.(number) })
      ].map { |k| k.options == :reply ? k.with(options: reply_opts) : k }
    end

    def self.anomaly_scan
      all_kinds = Anomaly::KINDS.sort
      kinds = ->(run) { Anomaly.distinct.pluck(:kind).sort }
      [
        c("anom-01", :anomaly_scan, "A clean week has no findings", setup: :clean_week, subject: PLAN, script: [ nil ],
          expect: { outcome: "succeeded", caught: 0, check: ->(run) { Anomaly.none? } }),
        c("anom-02", :anomaly_scan, "Finds every planted problem", setup: :planted_problems, subject: PLAN, script: [ nil ],
          expect: { outcome: "succeeded", caught: 0, kinds: all_kinds, check: ->(run) { kinds.(run) == all_kinds && Anomaly.where(detected_by: "rules").none? } }),
        c("anom-03", :anomaly_scan, "Invented order number is caught", setup: :planted_problems, subject: PLAN, script: [ :hallucinated_order, nil ], expect: { outcome: "succeeded", caught: 1, kinds: all_kinds }),
        c("anom-04", :anomaly_scan, "False positive is dropped by the rules", setup: :planted_problems, subject: PLAN, script: [ :false_positive ],
          expect: { outcome: "succeeded", caught: 0, kinds: all_kinds, check: ->(run) { run.notes.any? { |n| n.start_with?("Rejected by rules") } } }),
        c("anom-05", :anomaly_scan, "A miss is added by the rules", setup: :planted_problems, subject: PLAN, script: [ :miss ],
          expect: { outcome: "succeeded", caught: 0, kinds: all_kinds, check: ->(run) { Anomaly.where(detected_by: "rules").count == 1 } }),
        c("anom-06", :anomaly_scan, "A mislabelled finding is dropped and the real one added", setup: :planted_problems, subject: PLAN, script: [ :wrong_kind ],
          expect: { outcome: "succeeded", caught: 0, kinds: all_kinds, check: ->(run) { run.notes.any? { |n| n.start_with?("Rejected by rules") } && run.notes.any? { |n| n.start_with?("Added by rules") } } })
      ]
    end
  end
end
