module Imports
  # Adapter for Shopify's order JSON (the shape of an orders/create webhook or an
  # Admin API export). Normalises to the same rows as ShopifyCsv.
  #
  # A live webhook would plug in here: POST /webhooks/shopify/orders → verify the
  # X-Shopify-Hmac-Sha256 header → Imports::ShopifyJson.call(request.raw_post).
  # (Not built: this demo has no external services. See README.)
  class ShopifyJson
    def self.call(json, filename: nil) = ShopifyOrders.new(parse(json), source: "shopify_json", filename:).call

    def self.parse(json)
      data = json.is_a?(String) ? JSON.parse(json) : json
      orders = data.is_a?(Hash) ? (data["orders"] || [ data ]) : Array(data)
      orders.each_with_index.map do |o, i|
        attrs = Array(o["note_attributes"]).to_h { |a| [ a["name"], a["value"] ] }
        customer = o["customer"] || {}
        {
          line: i + 1, number: (o["name"] || o["order_number"]).to_s.delete_prefix("#").then { |n| n.start_with?("AT-") ? n : "AT-#{n}" },
          created_at: o["created_at"], financial_status: o["financial_status"],
          name: [ customer["first_name"], customer["last_name"] ].compact.join(" "), email: o["email"] || customer["email"],
          phone: customer["phone"] || o["phone"], postcode: o.dig("shipping_address", "zip"),
          slot: attrs["Delivery Date"] || attrs["delivery_date"],
          items: Array(o["line_items"]).map { |li| { title: li["title"], quantity: li["quantity"] } },
          discount_code: Array(o["discount_codes"]).first&.dig("code"),
          delivery_fee: Array(o["shipping_lines"]).sum { |s| s["price"].to_f },
          subtotal: o["subtotal_price"], discount: o["total_discounts"], total: o["total_price"]
        }
      end
    rescue JSON::ParserError => e
      raise ShopifyOrders::Error, "Not valid JSON: #{e.message}"
    end
  end
end
