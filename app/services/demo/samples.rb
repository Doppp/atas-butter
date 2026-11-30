require "csv"

module Demo
  # Sample import files dated relative to today, so "Import sample" always lands in
  # an open week. Fictional customers only.
  module Samples
    NAMES = [ %w[Mei Lin], %w[Arjun Menon], %w[Sophie Koh], %w[Hafiz Ismail], %w[Grace Teo], %w[Daniel Ong],
              %w[Nurul Aziz], %w[Ethan Low], %w[Clara Sim], %w[Ravi Pillai], %w[Joanne Chew], %w[Marcus Yeo] ].freeze
    SHOPIFY_HEADERS = [ "Order Number", "Created At", "Financial Status", "First Name", "Last Name", "Email", "Contact Number",
                        "Postal Code", "Delivery Date", "Order Items", "Order Quantities", "Discount Code", "Delivery Fee",
                        "Subtotal Price", "Total Discounts", "Final Price" ].freeze

    def self.shopify_csv(now: Time.current, seed: 11, count: 12)
      rng = Random.new(seed)
      friday = Production::Calendar.next_open_delivery_date(now)
      base = [ now - 1.day, Production::Calendar.new(friday).order_cutoff_at - 6.days ].max
      number = 9001 + (Order.where("number LIKE 'AT-9%'").count)
      CSV.generate do |csv|
        csv << SHOPIFY_HEADERS
        count.times do |i|
          first, last = NAMES[i % NAMES.size]
          items = [ [ "Kombu Butter - 50g", 1 + rng.rand(3) ] ]
          items << [ [ "Smoked Cultured Butter - 50g", "Taster Pack", "Atas Butter Box - Kombu / Yuzu / Mala", "Salted Cultured Butter - 25g" ].sample(random: rng), 1 ] if rng.rand < 0.7
          items << [ "Cultured Buttermilk", 1 ] if rng.rand < 0.15
          subtotal = items.sum { |t, q| (Sku.find_by(shopify_title: t)&.price_cents || 5000) * q } / 100.0
          pickup = rng.rand < 0.5
          fee = pickup || subtotal > 119 ? 0 : 8
          slot = pickup ? "#{friday},13:00-18:00,storePickup,Atas Butter" : "#{friday},14:00-19:00,localDelivery,Atas Butter"
          csv << [ "AT-#{number + i}", (base + (i * 37).minutes).strftime("%Y-%m-%d %H:%M"), rng.rand < 0.75 ? "paid" : "pending",
                   first, last, "#{first.downcase}.#{last.downcase}.sample@example.com", format("+65 0000 9%03d", i),
                   format("%02d%04d", [ 10, 23, 46, 52, 56, 79 ].sample(random: rng), rng.rand(10_000)), slot,
                   items.map(&:first).join(", "), items.map(&:last).join(", "), "", format("%.2f", fee),
                   format("%.2f", subtotal), "0.00", format("%.2f", subtotal + fee) ]
        end
      end
    end

    def self.google_form_csv(now: Time.current, seed: 5, count: 6)
      rng = Random.new(seed)
      friday = Production::Calendar.next_open_delivery_date(now)
      flavours = Flavour.pluck(:name)
      headers = [ "Timestamp", "Email", "Mobile Number", "Name", "When Would You Like Your Butter?", "Delivery Address", "Postal Code",
                  "If you have a promo code, enter it here", "How Many Litres of Buttermilk ($10/L) Would You Like?",
                  "How many butters would you like to order?", *(1..12).map { |n| "Butter #{n}" } ]
      CSV.generate do |csv|
        csv << headers
        count.times do |i|
          first, last = NAMES[(i + 5) % NAMES.size]
          size = [ 3, 3, 3, 6, 6, 12 ][i % 6]
          butters = Array.new(size) { flavours.sample(random: rng) }
          csv << [ (now - (2 * i + 1).hours).strftime("%Y-%m-%d %H:%M:%S"), "#{first.downcase}.#{last.downcase}.form@example.com",
                   format("+65 0000 8%03d", i), "#{first} #{last}", friday.strftime("%A %-d %B %Y (2pm-7pm)"), "(not stored)",
                   format("%02d%04d", [ 18, 52, 81, 98 ].sample(random: rng), rng.rand(10_000)), "", rng.rand < 0.2 ? 1 : 0,
                   "#{size} slabs", *butters, *Array.new(12 - size, nil) ]
        end
      end
    end
  end
end
