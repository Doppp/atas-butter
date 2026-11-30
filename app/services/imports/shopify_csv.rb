require "csv"

module Imports
  # Parses a Shopify order export shaped like the original "Shopify Raw Data" tab:
  #   Order Number, Created At, Financial Status, First Name, Last Name, Email,
  #   Contact Number, Postal Code, Delivery Date, Order Items, Order Quantities,
  #   Discount Code, Delivery Fee, Subtotal Price, Total Discounts, Final Price
  # "Order Items" / "Order Quantities" are parallel comma-separated lists, and
  # "Delivery Date" is Shopify's slot string, e.g. "2026-12-04,14:00-19:00,localDelivery,Atas Butter".
  class ShopifyCsv
    def self.call(io, filename: nil) = ShopifyOrders.new(parse(io), source: "shopify_csv", filename:).call

    def self.parse(io)
      text = io.respond_to?(:read) ? io.read : io.to_s
      CSV.parse(text.sub(/\A\xEF\xBB\xBF/, ""), headers: true).map.with_index(2) do |row, line|
        items = row["Order Items"].to_s.split(",").map(&:strip)
        qtys = row["Order Quantities"].to_s.split(",").map(&:strip)
        {
          line:, number: row["Order Number"], created_at: row["Created At"], financial_status: row["Financial Status"],
          name: [ row["First Name"], row["Last Name"] ].compact.join(" ").strip, email: row["Email"],
          phone: row["Contact Number"], postcode: row["Postal Code"], slot: row["Delivery Date"],
          items: items.zip(qtys).map { |title, q| { title:, quantity: q } },
          discount_code: row["Discount Code"], delivery_fee: row["Delivery Fee"], subtotal: row["Subtotal Price"],
          discount: row["Total Discounts"], total: row["Final Price"]
        }
      end
    end
  end
end
