module Agent
  module Mock
    # What a model might write, built from the brand's original email templates.
    class CustomerMessage
      FAULTS = %i[malformed wrong_price wrong_date missing_order_number placeholder_leak overpromise].freeze

      def initialize(context, rng)
        @c = context
        @rng = rng
      end

      def generate(fault: nil)
        msg = template(tone: @rng.rand < 0.5 ? :warm : :brief)
        body = msg["body"]
        case fault
        when :wrong_price then body = body.sub(@c["total"], format("$%.2f", @c["total"].delete("$").to_f + [ 2, 5, 10 ].sample(random: @rng)))
        when :wrong_date
          real = [ @c["slot_date"], @c["payment_due"] ].compact.map { |d| d[/\d{1,2}/].to_i }
          wrong = ((1..28).to_a - real - real.map { |d| d + 1 }).sample(random: @rng)
          body = body.sub(/\d{1,2} (?=#{Agent::Tasks::CustomerMessage::MONTHS})/, "#{wrong} ")
        when :missing_order_number
          body = body.gsub(@c["order_number"], "your order")
          msg["subject"] = msg["subject"].gsub(@c["order_number"], "your order")
        when :placeholder_leak then body = body.sub(@c["first_name"], "{{first_name}}")
        when :overpromise then body = body.sub("Team Atas Butter", "As an apology, here's a voucher for a free slab on your next order.\n\nTeam Atas Butter")
        end
        json = { "channel" => "email", "subject" => msg["subject"], "body" => body }.to_json
        fault == :malformed ? json.sub('"body"', "body").delete_suffix("}") : json
      end

      def template(tone:)
        send(@c["kind"], tone).then { |subject, body| { "channel" => "email", "subject" => subject, "body" => body } }
      end

      private

      def greeting(tone) = tone == :warm ? "Hi #{@c['first_name']}!" : "Hi #{@c['first_name']},"
      def sign_off = "\n\nTeam Atas Butter"
      def items = @c["items"].map { |i| "• #{i}" }.join("\n")
      def biz(k) = @c.dig("business", k)

      def confirmation(tone)
        [ "Your Atas Butter order #{@c['order_number']}",
          "#{greeting(tone)}\n\nThank you for ordering with Atas Butter. Your order #{@c['order_number']} is confirmed:\n\n#{items}\n\n" \
          "Total: #{@c['total']}\n\nPlease PayNow #{@c['total']} to UEN #{biz('paynow_uen')} by #{@c['payment_due']}, or your order may be voided. " \
          "Use #{@c['order_number']} as the reference and send us the payment screenshot on WhatsApp (#{biz('whatsapp')}) or by replying to this email." \
          "#{"\n\nWe'll see you on #{@c['slot_date']}!" if tone == :warm}#{sign_off}" ]
      end

      def reminder(tone)
        where =
          if @c["fulfilment"] == "pickup"
            "Your pickup for #{@c['order_number']} is on #{@c['slot_date']} (#{@c['slot_window']}) at #{biz('pickup_address')}."
          else
            "Your delivery for #{@c['order_number']} is on #{@c['slot_date']} (#{@c['slot_window']}) to postcode #{@c['postcode']}. " \
              "The driver will call when they're near. If no one picks up, they'll leave, and redelivery fees apply. " \
              "If you'd like the butter left in a cooler bag, send us a photo of the drop-off spot on WhatsApp (#{biz('whatsapp')}) and write #{@c['order_number']} on the sign."
          end
        [ "Reminder: #{@c['order_number']} on #{@c['slot_date']}",
          "#{greeting(tone)}\n\n#{where}\n\n#{tone == :warm ? 'Once it arrives, pop the butter into the fridge straight away so it stays fresh.' : 'Please refrigerate on arrival.'}#{sign_off}" ]
      end

      def payment_chaser(tone)
        [ "Payment for #{@c['order_number']}",
          "#{greeting(tone)}\n\nWe haven't received payment for #{@c['order_number']} (#{@c['total']}), which was due #{@c['payment_due']}. " \
          "If you'd still like your butter for #{@c['slot_date']}, please PayNow #{@c['total']} to UEN #{biz('paynow_uen')} today with #{@c['order_number']} as the reference. " \
          "#{tone == :warm ? "If you've already paid, just reply with the screenshot and we'll sort it out." : 'Unpaid orders are released before production starts.'}#{sign_off}" ]
      end

      def delivery_issue_reply(tone)
        [ "Re: your order #{@c['order_number']}",
          "#{greeting(tone)}\n\nThank you for letting us know, and we're sorry about this. We've passed your message about #{@c['order_number']} to the team, " \
          "and someone will get back to you today about next steps. #{tone == :warm ? 'A photo on WhatsApp (' + biz('whatsapp') + ') would help us look into it quickly.' : ''}#{sign_off}" ]
      end
    end
  end
end
