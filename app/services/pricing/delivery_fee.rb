module Pricing
  # Original rule (Orders tabs, column "Delivery"):
  #   price > $119 → free; else postcode tier ($12 / $18 / $24) or $8 by default.
  # Fix: the fee is now actually added to the order total (the original computed it
  # but never charged it). Pickup is free.
  class DeliveryFee
    FREE_OVER_CENTS = 11_900

    Result = Data.define(:fee_cents, :zone, :reason)

    def self.call(postcode:, subtotal_cents:, fulfilment: "delivery")
      return Result.new(fee_cents: 0, zone: nil, reason: "pickup") if fulfilment == "pickup"
      return Result.new(fee_cents: 0, zone: nil, reason: "free over $119") if subtotal_cents > FREE_OVER_CENTS
      zone = DeliveryZone.for_postcode(postcode) or raise ArgumentError, "no default delivery zone configured"
      Result.new(fee_cents: zone.fee_cents, zone:, reason: zone.name)
    end
  end
end
