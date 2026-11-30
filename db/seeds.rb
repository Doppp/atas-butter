# Catalog, recipes, suppliers, delivery zones and promos from config/catalog.yml,
# then deterministic synthetic orders dated relative to today (no real customer data).
Catalog::Loader.call
gen = Demo::Generator.call
puts "Catalog: #{Flavour.count} flavours, #{Sku.count} SKUs, #{Ingredient.count} ingredients, #{Supplier.count} suppliers"
puts "Demo data: #{Order.count} orders (#{gen.stats[:rejected]} refused by capacity/promo rules), " \
     "#{Customer.count} customers, #{ProductionWeek.count} production weeks, #{ButterLot.count} butter lots"
