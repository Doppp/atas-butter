module Production
  # Leftover raw butter carried between weeks.
  #
  # Raw butter is plain (salt and flavourings are added at the flavour stage),
  # so a lot can serve either base batch. Oldest butter is used first, and only
  # the remaining shortfall is churned fresh.
  class ButterStock
    Available = Data.define(:lot, :available_g)
    Use = Data.define(:lot, :grams)

    def self.available_for(week_date, flavour_on:, except_week: nil)
      ButterLot.usable_on(flavour_on).includes(:allocations, :production_week)
               .reject { |lot| lot.production_week && lot.production_week.delivery_date >= week_date } # only earlier weeks
               .map { |lot| Available.new(lot:, available_g: lot.remaining_g(except_week:)) }
               .select { |a| a.available_g.positive? }
    end

    # Allocate `available` stock (FIFO) to the bases' butter needs.
    # Tries both base orders and keeps the one that needs fewer churns
    # (ties: salted first), since stock only saves a churn when it crosses a 1.8 kg boundary.
    def self.allocate(needs, available, per_churn:)
      orders = [ needs.keys, needs.keys.reverse ].uniq
      orders.map { |order| greedy(order, needs, available, per_churn) }
            .min_by { |r| r[:churns] }
    end

    def self.greedy(order, needs, available, per_churn)
      pool = available.map { |a| [ a.lot, a.available_g ] }
      uses = Hash.new { |h, k| h[k] = [] }
      order.each do |base|
        want = needs[base]
        pool.each do |entry|
          break if want <= 0
          take = [ entry[1], want ].min
          next unless take.positive?
          uses[base] << Use.new(lot: entry[0], grams: take)
          entry[1] -= take
          want -= take
        end
      end
      churns = needs.sum { |base, need| ((need - uses[base].sum(BigDecimal(0), &:grams)) / per_churn).ceil }
      { uses:, churns: }
    end
  end
end
