module Production
  # Result of Planner#call. Keeps BigDecimal precision in memory;
  # #as_json rounds for storage and display (grams/ml to 2 dp).
  Plan = Data.define(:delivery_date, :generated_at, :schedule, :order_cutoff_at, :best_before, :stock, :carry_forward,
                     :order_stats, :slots, :lines, :batches, :ingredients, :warnings, :totals, :buffer) do
    # { ButterLot => grams } taken from carried-over stock.
    def stock_uses
      batches.flat_map { |b| b[:stock_uses] }.each_with_object(Hash.new(BigDecimal(0))) { |u, h| h[u.lot] += u.grams }
    end

    def flavour_summary
      lines.group_by { |l| l.sku.flavour }.map do |flavour, ls|
        {
          code: flavour.code, name: flavour.name, base: flavour.base,
          packs: ls.to_h { |l| [ l.sku.size_g, l.quantity ] },
          butter_g: ls.sum(BigDecimal(0), &:butter_g)
        }
      end
    end

    def butter_for(flavour_code)
      lines.select { |l| l.sku.flavour.code == flavour_code }.sum(BigDecimal(0), &:butter_g)
    end

    def batch(base) = batches.find { |b| b[:base] == base.to_s }

    def ingredient(key) = ingredients.find { |i| i[:key] == key.to_s }

    def warning_codes = warnings.map(&:code)

    def as_json(*)
      r = ->(v) { v.is_a?(BigDecimal) || v.is_a?(Rational) ? v.to_f.round(2) : v }
      {
        "delivery_date" => delivery_date.iso8601,
        "generated_at" => generated_at.iso8601,
        "order_cutoff_at" => order_cutoff_at.iso8601,
        "best_before" => best_before.iso8601,
        "schedule" => schedule.map { |s| s.transform_keys(&:to_s).merge("date" => s[:date].iso8601) },
        "orders" => order_stats.deep_stringify_keys,
        "slots" => slots.map { |s| s.transform_keys(&:to_s).transform_values(&r) },
        "lines" => lines.map do |l|
          { "sku" => l.sku.code, "flavour" => l.sku.flavour.code, "base" => l.sku.flavour.base,
            "size_g" => l.sku.size_g, "quantity" => l.quantity, "butter_g" => r.(l.butter_g),
            "ingredients" => l.ingredients.to_h { |ing, amt| [ ing.key, r.(amt) ] } }
        end,
        "flavours" => flavour_summary.map { |f| f.transform_keys(&:to_s).merge("butter_g" => r.(f[:butter_g]), "packs" => f[:packs].transform_keys(&:to_s)) },
        "batches" => batches.map do |b|
          b.except(:stock_uses).transform_keys(&:to_s).transform_values(&r)
           .merge("stock_uses" => b[:stock_uses].map { |u| { "lot_id" => u.lot.id, "grams" => r.(u.grams) } })
        end,
        "stock" => stock.map do |s|
          s.transform_keys(&:to_s).transform_values(&r).merge("churned_on" => s[:churned_on].iso8601, "usable_until" => s[:usable_until].iso8601)
        end,
        "carry_forward" => { "grams" => r.(carry_forward[:grams]), "churned_on" => carry_forward[:churned_on].iso8601,
                             "usable_until" => carry_forward[:usable_until].iso8601 },
        "ingredients" => ingredients.map do |i|
          i.transform_keys(&:to_s).transform_values(&r).merge("needed_on" => i[:needed_on].iso8601, "order_by" => i[:order_by].iso8601)
        end,
        "warnings" => warnings.map { |w| w.to_h.transform_keys(&:to_s) },
        "totals" => totals.transform_keys(&:to_s).transform_values(&r),
        "buffer" => buffer
      }
    end
  end
end
