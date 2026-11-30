module Agent
  module Tasks
    # Drafts a customer message from the order's facts, based on the original
    # Zapier email templates: confirmation (PayNow by D+1), delivery/pickup reminder,
    # payment chaser, and replies to customer issues.
    #
    # Rules check every price and date in the text against the order, require the
    # order number and the customer's name, block unfilled placeholders, and block
    # promises of refunds, credits or discounts (only a human can offer those).
    # Nothing is sent until approved, and "sent" means the in-app outbox: no email
    # leaves the app.
    class CustomerMessage < Base
      KINDS = %w[confirmation reminder payment_chaser delivery_issue_reply].freeze
      MONTHS = Date::MONTHNAMES.compact.join("|")
      PROMISE = /\b(refund|reimburse|compensat|credit note|free (replacement|delivery|slab|butter|box)|discount code|voucher|on the house|money back)\b/i

      def order = subject
      def kind = options.fetch(:kind).to_s
      def inbound = (Message.find_by(id: options[:in_reply_to_id]) if options[:in_reply_to_id])

      def initialize(subject, **options)
        super
        raise ArgumentError, "unknown message kind #{kind}" unless KINDS.include?(kind)
      end

      def context
        slot = order.delivery_slot
        {
          "kind" => kind, "order_number" => order.number, "first_name" => order.customer.name.split.first,
          "status" => order.status, "fulfilment" => order.fulfilment,
          "items" => order.line_items.includes(:sku, components: :sku).map { |li| item_line(li) },
          "subtotal" => money(order.subtotal_cents), "discount" => (money(order.discount_cents) if order.discount_cents.positive?),
          "delivery_fee" => money(order.delivery_fee_cents), "total" => money(order.total_cents),
          "slot_date" => slot.date.strftime("%A %-d %B"), "slot_window" => window(slot.window), "postcode" => order.postcode,
          "payment_due" => order.payment_due_at&.strftime("%A %-d %B"),
          "business" => Business.details.slice("name", "pickup_address", "paynow_uen", "whatsapp", "email"),
          "customer_message" => inbound&.body
        }.compact
      end

      def prompt
        <<~PROMPT
          You write customer emails for Atas Butter, a small cultured-butter maker in Singapore.
          Write a #{kind.humanize.downcase} for the order in the context. Use only the facts given:
          exact prices, dates, order number and the customer's first name. Keep the friendly tone
          of the brand ("Hi Aiden!", sign off "Team Atas Butter"). Never promise refunds, credits,
          discounts or free items; if the customer asks for one, say the team will follow up.
          Reply with JSON only: {"channel": "email", "subject": "...", "body": "..."}
        PROMPT
      end

      def validate(output)
        errors = []
        subject_line, body = output["subject"].to_s, output["body"].to_s
        errors << "subject is missing or too long" unless subject_line.length.between?(5, 120)
        errors << "body is missing or not between 60 and 2000 characters" unless body.length.between?(60, 2000)
        errors << "channel must be email" unless output["channel"] == "email"
        text = "#{subject_line}\n#{body}"
        errors << "doesn't mention order #{order.number}" unless text.include?(order.number)
        errors << "doesn't greet #{context['first_name']} by name" unless body.include?(context["first_name"])
        errors << "contains an unfilled placeholder" if text.match?(/\{\{|\}\}|\[(name|order|total)\]/i)

        allowed_amounts = allowed_money
        text.scan(/\$\s?\d[\d,]*(?:\.\d{2})?/).uniq.each do |amt|
          norm = format("$%.2f", amt.delete("$, ").to_f)
          errors << "mentions #{amt}, which isn't a price on this order (#{allowed_amounts.to_a.join(', ')})" unless allowed_amounts.include?(norm)
        end
        allowed_dates = [ order.delivery_slot.date, order.payment_due_at&.to_date, Date.current ].compact.map { |d| d.strftime("%-d %B") }
        text.scan(/\b(\d{1,2} (?:#{MONTHS}))\b/).flatten.uniq.each do |d|
          errors << "mentions #{d}, which isn't this order's date (#{allowed_dates.uniq.join(', ')})" unless allowed_dates.include?(d)
        end
        if (m = text.match(PROMISE))
          errors << "offers \"#{m[0]}\". Only a human can offer compensation or discounts"
        end
        errors.concat(precondition_errors)
        [ errors, [] ]
      end

      def fallback = Mock::CustomerMessage.new(context, Random.new(0)).template(tone: :warm)

      def propose!(run, output, from_fallback:)
        message = Message.create!(order:, kind:, channel: "email", subject: output["subject"], body: output["body"],
                                  status: "draft", in_reply_to: inbound)
        [ Proposal.create!(agent_run: run, kind: "message", subject: message, from_fallback:,
                           summary: "#{kind.humanize} for #{order.number} (#{order.customer.display_name})",
                           payload: output.merge("order_number" => order.number, "kind" => kind)) ]
      end

      def self.apply!(proposal, by:) = proposal.subject.deliver!
      def self.discard!(proposal) = proposal.subject.update!(status: "rejected")

      private

      def precondition_errors
        case kind
        when "reminder" then order.paid? ? [] : [ "reminders go to paid orders only (#{order.number} is #{order.status.humanize.downcase})" ]
        when "payment_chaser" then order.pending_payment? ? [] : [ "#{order.number} isn't awaiting payment" ]
        when "delivery_issue_reply" then inbound ? [] : [ "no customer message to reply to" ]
        else order.cancelled? ? [ "#{order.number} is cancelled" ] : []
        end
      end

      def allowed_money
        lines = order.line_items.flat_map { |li| [ li.unit_price_cents, li.unit_price_cents * li.quantity ] }
        ([ order.total_cents, order.subtotal_cents, order.delivery_fee_cents, order.discount_cents ] + lines).map { |c| money(c) }.to_set
      end

      def item_line(li)
        extra = li.sku.box? ? " (#{li.components.map { |c| "#{c.quantity} #{c.sku.flavour.name}" }.join(', ')})" : ""
        "#{li.quantity} × #{li.sku.name}#{extra}"
      end

      def window(w)
        from, to = w.split("-").map { |t| Time.zone.parse(t) }
        "#{from.strftime('%-l%P')}–#{to.strftime('%-l%P')}"
      end
    end
  end
end
