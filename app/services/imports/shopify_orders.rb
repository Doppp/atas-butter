module Imports
  # Creates orders from normalised Shopify rows (from ShopifyCsv, or a JSON/webhook adapter).
  # Idempotent on (channel, external_ref): re-importing the same export skips existing orders.
  # Every row is validated; bad rows are recorded on the ImportBatch, not half-imported.
  class ShopifyOrders
    STATUS = {
      "paid" => "paid", "pending" => "pending_payment", "authorized" => "pending_payment",
      "partially_paid" => "pending_payment", "refunded" => "refunded", "voided" => "cancelled",
      "cancelled" => "cancelled", "expired" => "expired"
    }.freeze
    SLOT_KIND = { "localDelivery" => "delivery", "storePickup" => "pickup" }.freeze

    Error = Class.new(StandardError)

    def initialize(rows, source:, filename: nil)
      @rows = rows
      @batch = ImportBatch.new(source:, filename:)
    end

    def call
      @batch.rows_count = @rows.size
      errors = []
      @rows.each do |row|
        result = import_row(row)
        result == :skipped ? @batch.skipped_count += 1 : @batch.created_count += 1
      rescue Error, ActiveRecord::RecordInvalid => e
        errors << { "line" => row[:line], "order" => row[:number], "error" => e.message }
      end
      @batch.row_errors = errors
      @batch.save!
      @batch
    end

    private

    def import_row(row)
      ref = row[:number].to_s.strip
      raise Error, "missing order number" if ref.empty?
      return :skipped if Order.exists?(channel: "shopify", external_ref: ref)

      ApplicationRecord.transaction do
        placed_at = parse_time(row[:created_at])
        status = STATUS.fetch(row[:financial_status].to_s.strip.downcase.presence || "pending") do |s|
          raise Error, "unknown financial status #{s.inspect}"
        end
        order = Order.new(
          number: ref, external_ref: ref, channel: "shopify", status:,
          customer: customer_for(row), delivery_slot: slot_for(row[:slot]), import_batch: @batch,
          postcode: row[:postcode].to_s.strip.presence, promo_code: row[:discount_code].to_s.strip.upcase.presence,
          subtotal_cents: cents(row[:subtotal]), discount_cents: cents(row[:discount]),
          delivery_fee_cents: cents(row[:delivery_fee]), total_cents: cents(row[:total]),
          placed_at:, paid_at: (placed_at if status == "paid"),
          # Original PayNow rule: pay by the day after ordering, or the order is voided.
          payment_due_at: (placed_at + 1.day).end_of_day
        )
        raise Error, "order has no items" if row[:items].blank?
        row[:items].each { |item| build_line(order, item) }
        order.save!
      end
    end

    def build_line(order, item)
      title = item[:title].to_s.strip
      qty = Integer(item[:quantity].to_s, exception: false)
      raise Error, "bad quantity for #{title.inspect}" unless qty&.positive?

      sku = Sku.find_by(shopify_title: title)
      box = sku ? nil : Sku.where(kind: "box").find { |b| b.shopify_title_prefix && title.start_with?(b.shopify_title_prefix) }
      raise Error, "unknown item #{title.inspect}" unless sku || box

      line = order.line_items.build(sku: sku || box, quantity: qty, unit_price_cents: (sku || box).price_cents)
      return unless box

      names = title.delete_prefix(box.shopify_title_prefix).split("/").map(&:strip)
      raise Error, "#{title.inspect}: a box needs #{box.box_size} flavours" unless names.size == box.box_size
      names.tally.each do |name, n|
        flavour = Flavour.find_by(name:) || raise(Error, "unknown box flavour #{name.inspect}")
        line.components.build(sku: Sku.slabs.find_by!(flavour:, size_g: 50), quantity: n)
      end
    end

    def customer_for(row)
      email = row[:email].to_s.strip.downcase
      raise Error, "missing email" if email.empty?
      Customer.find_or_create_by!(email:) do |c|
        c.name = row[:name].presence || email.split("@").first
        c.phone = row[:phone].presence
      end
    end

    def slot_for(value)
      date, window, kind = value.to_s.split(",").map(&:strip)
      raise Error, "missing delivery slot" if date.blank? || window.blank?
      kind = SLOT_KIND.fetch(kind.to_s.sub(/-\d+\z/, "")) { raise Error, "unknown slot type #{kind.inspect}" }
      DeliverySlot.find_or_create_by!(date: Date.iso8601(date), kind:, window:)
    rescue Date::Error
      raise Error, "bad slot date #{date.inspect}"
    end

    def parse_time(value)
      Time.zone.parse(value.to_s) || raise(Error, "bad Created At #{value.inspect}")
    end

    def cents(value) = (BigDecimal(value.to_s.presence || "0") * 100).round.to_i
  end
end
