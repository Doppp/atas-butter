ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors)
    fixtures :all

    # The catalog (recipes, SKUs, suppliers) comes from config/catalog.yml, the same
    # data the app runs on, so the tests check the real recipes.
    setup { Catalog::Loader.call }

    # A delivery Friday used across tests: ferment Mon 7 Dec, churn Wed 9, pack Thu 10,
    # order cut-off Sat 5 Dec 23:59.
    FRIDAY = Date.new(2026, 12, 11)

    def slot(date: FRIDAY, kind: "delivery", window: "14:00-19:00", capacity: 250)
      DeliverySlot.find_or_create_by!(date:, kind:, window:) { |s| s.capacity_slabs = capacity }
    end

    # items: { "KB-50" => 3, "TP" => 1 }; boxes: [ %w[KB SM YZ], ... ] (flavour codes, one array per box)
    def create_order(items: {}, boxes: [], status: "paid", slot: self.slot, placed_at: Time.zone.parse("2026-12-01 10:00"),
                     payment_due_at: nil, number: nil)
      @seq = (@seq || 0) + 1
      customer = Customer.find_or_create_by!(email: "customer#{@seq}@example.com") { |c| c.name = "Customer #{@seq}" }
      order = Order.new(number: number || "T-#{@seq}", channel: "shopify", status:, customer:, delivery_slot: slot, postcode: "520111",
                        placed_at:, payment_due_at: payment_due_at || (placed_at + 1.day).end_of_day)
      items.each { |code, q| order.line_items.build(sku: Sku.find_by!(code:), quantity: q) }
      boxes.each do |codes|
        li = order.line_items.build(sku: Sku.find_by!(code: "ABB"), quantity: 1)
        codes.tally.each { |code, n| li.components.build(sku: Sku.find_by!(code: "#{code}-50"), quantity: n) }
      end
      order.save!
      order
    end
  end
end
