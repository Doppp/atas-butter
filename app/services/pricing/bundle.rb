module Pricing
  # 2023 Google Forms bundle pricing ("Orders (Q2 + Q3)"!BB), used when importing
  # form responses: 3 / 6 / 9 / 12 slabs = $38 / $68 / $98 / $120, buttermilk $10/L.
  # The original returned FALSE ($0) for any other size; this raises instead.
  module Bundle
    PRICES_CENTS = { 3 => 3_800, 6 => 6_800, 9 => 9_800, 12 => 12_000 }.freeze
    BUTTERMILK_CENTS_PER_L = 1_000

    InvalidSize = Class.new(ArgumentError)

    def self.price_cents(slabs:, buttermilk_l: 0)
      base = PRICES_CENTS.fetch(slabs) { raise InvalidSize, "no bundle for #{slabs} slabs (sizes: #{PRICES_CENTS.keys.join('/')})" }
      base + buttermilk_l.to_i * BUTTERMILK_CENTS_PER_L
    end
  end
end
