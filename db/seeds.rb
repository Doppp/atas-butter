# Catalog, recipes and suppliers from config/catalog.yml (idempotent).
Catalog::Loader.call
puts "Catalog: #{Flavour.count} flavours, #{Sku.count} SKUs, #{Ingredient.count} ingredients, #{Supplier.count} suppliers"
