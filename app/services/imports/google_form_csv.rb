require "csv"

module Imports
  # Imports 2023-style Google Form responses ("Order Responses (Q2 + Q3)" layout):
  #   Timestamp, Email, Mobile Number, Name, When Would You Like Your Butter?,
  #   Delivery Address, Postal Code, If you have a promo code..., How Many Litres of
  #   Buttermilk..., How many butters would you like to order?, Butter 1 … Butter 12
  #
  # Each "Butter n" cell holds a flavour name; empty cells are ignored. Prices use the
  # 2023 bundle tiers (Pricing::Bundle). Unlike the sheet, the delivery fee is charged,
  # promos go through PromoCheck, and capacity is checked before the order is accepted
  # (Orders::Place), so a full slot rejects the response instead of overselling it.
  # Street addresses are not stored; only the postcode is kept.
  class GoogleFormCsv
    Error = Class.new(StandardError)
    DATE = /(\d{1,2} \w+ \d{4})\s*\((\d{1,2})(am|pm)\s*-\s*(\d{1,2})(am|pm)\)/i

    def self.call(io, filename: nil) = new(io, filename:).call

    def initialize(io, filename: nil)
      @text = io.respond_to?(:read) ? io.read : io.to_s
      @batch = ImportBatch.new(source: "google_form_csv", filename:)
    end

    def call
      rows = CSV.parse(@text.sub(/\A\xEF\xBB\xBF/, ""), headers: true)
      errors = []
      rows.each.with_index(2) do |row, line|
        @batch.rows_count += 1
        import_row(row) == :skipped ? @batch.skipped_count += 1 : @batch.created_count += 1
      rescue Error, Pricing::Bundle::InvalidSize => e
        errors << { "line" => line, "order" => row["Email"].to_s.sub(/(?<=.).+(?=@)/, "…"), "error" => e.message }
      end
      @batch.row_errors = errors
      @batch.save!
      @batch
    end

    private

    def import_row(row)
      email = row["Email"].to_s.strip.downcase
      ref = Digest::SHA256.hexdigest("#{row['Timestamp']}|#{email}")[0, 16]
      return :skipped if Order.exists?(channel: "form", external_ref: ref)

      placed_at = Time.zone.parse(row["Timestamp"].to_s) or raise Error, "bad Timestamp"
      slot = slot_for(row["When Would You Like Your Butter?"] || row["Date"])
      flavours = row.headers.select { |h| h.to_s.match?(/\AButter \d+\z/) }.map { |h| row[h] }.compact_blank
      raise Error, "no butters chosen" if flavours.empty?
      Pricing::Bundle.price_cents(slabs: flavours.size) # rejects sizes the form never offered
      litres = row.to_h.find { |k, _| k.to_s.start_with?("How Many Litres") }&.last.to_i

      items = flavours.tally.map do |name, n|
        flavour = Flavour.find_by(name: name.to_s.sub(/ Butter\z/i, "").strip) || raise(Error, "unknown flavour #{name.inspect}")
        { sku: "#{flavour.code}-50", quantity: n }
      end
      items << { sku: "BM", quantity: litres } if litres.positive?

      result = Orders::Place.call(
        customer: { email:, name: row["Name"], phone: row["Mobile Number"] }, slot:, items:, channel: "form",
        postcode: row.to_h.find { |k, _| k.to_s.strip == "Postal Code" }&.last.to_s.strip,
        promo_code: row.to_h.find { |k, _| k.to_s.start_with?("If you have a promo code") }&.last,
        placed_at:, external_ref: ref, import_batch: @batch.tap { |b| b.save! if b.new_record? }
      )
      raise Error, result.errors.join("; ") unless result.ok?
      reprice_as_bundle(result.order, flavours.size, litres)
    end

    # Form orders were sold as bundles: replace the per-slab subtotal with the bundle price.
    def reprice_as_bundle(order, slabs, litres)
      subtotal = Pricing::Bundle.price_cents(slabs:, buttermilk_l: litres)
      promo = Pricing::PromoCheck.call(code: order.promo_code, email: order.customer.email, subtotal_cents: subtotal, except_order: order)
      fee = Pricing::DeliveryFee.call(postcode: order.postcode, subtotal_cents: subtotal, fulfilment: order.fulfilment).fee_cents
      order.update!(subtotal_cents: subtotal, discount_cents: promo.discount_cents, delivery_fee_cents: fee,
                    total_cents: subtotal - promo.discount_cents + fee)
    end

    def slot_for(value)
      m = DATE.match(value.to_s) or raise Error, "can't read delivery date #{value.inspect}"
      date = Date.parse(m[1])
      from = to24(m[2], m[3])
      to = to24(m[4], m[5])
      DeliverySlot.find_or_create_by!(date:, kind: "delivery", window: format("%02d:00-%02d:00", from, to))
    rescue Date::Error
      raise Error, "bad delivery date #{value.inspect}"
    end

    def to24(hour, meridiem)
      h = hour.to_i % 12
      meridiem.downcase == "pm" ? h + 12 : h
    end
  end
end
