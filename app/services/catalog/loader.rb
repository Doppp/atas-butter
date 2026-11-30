module Catalog
  # Loads suppliers, ingredients, flavours/recipes and SKUs from config/catalog.yml.
  # Idempotent: safe to run on every seed.
  class Loader
    def self.call(path = Rails.root.join("config/catalog.yml")) = new(YAML.load_file(path)).call

    def initialize(data)
      @data = data
    end

    def call
      ApplicationRecord.transaction do
        suppliers = load_suppliers
        ingredients = load_ingredients(suppliers)
        flavours = load_flavours(ingredients)
        load_skus(flavours)
        load_delivery_zones
        load_promos
      end
      self
    end

    # "125/175" → BigDecimal(0.714285714286)
    def self.ratio(value)
      num, den = value.to_s.split("/")
      r = den ? Rational(Integer(num), Integer(den)) : Rational(value.to_s)
      BigDecimal(r, 14).round(12)
    end

    private

    def load_suppliers
      @data.fetch("suppliers").to_h do |s|
        rec = Supplier.find_or_initialize_by(key: s["key"])
        rec.update!(s.slice("name", "lead_time_days", "order_cutoff", "min_order_cents", "delivers_weekends").reverse_merge("delivers_weekends" => false))
        [ s["key"], rec ]
      end
    end

    def load_ingredients(suppliers)
      @data.fetch("ingredients").to_h do |i|
        rec = Ingredient.find_or_initialize_by(key: i["key"])
        rec.update!(i.slice("name", "unit", "needed_at", "pack_size", "pack_label", "pack_price_cents", "on_hand").reverse_merge("on_hand" => 0)
                     .merge(supplier: suppliers.fetch(i["supplier"])))
        [ i["key"], rec ]
      end
    end

    def load_flavours(ingredients)
      @data.fetch("flavours").each_with_index.to_h do |f, idx|
        rec = Flavour.find_or_initialize_by(code: f["code"])
        rec.update!(name: f["name"], base: f["base"], butter_ratio: self.class.ratio(f["butter_ratio"]), position: idx)
        keep = f.fetch("ingredients").map do |key, amount|
          ri = rec.recipe_ingredients.find_or_initialize_by(ingredient: ingredients.fetch(key))
          ri.update!(per_100g_butter: BigDecimal(amount.to_s))
          ri.id
        end
        rec.recipe_ingredients.where.not(id: keep).destroy_all
        [ f["code"], rec ]
      end
    end

    def load_delivery_zones
      (@data["delivery_zones"] || []).each do |z|
        DeliveryZone.find_or_initialize_by(name: z["name"])
                    .update!(fee_cents: z["fee_cents"], prefixes: z["prefixes"] || [], default_zone: z["default"] == true)
      end
    end

    def load_promos
      (@data["promos"] || []).each do |p|
        Promo.find_or_initialize_by(code: p["code"])
             .update!(p.slice("discount_type", "percent_off", "amount_off_cents", "per_customer_limit",
                              "max_redemptions", "whitelist_only", "description").reverse_merge("whitelist_only" => false))
      end
    end

    def load_skus(flavours)
      spec = @data.fetch("skus")
      pos = 0
      spec.fetch("slab_titles").each do |code, title|
        spec.fetch("slab_sizes").each do |size, price|
          Sku.find_or_initialize_by(code: "#{code}-#{size}").update!(
            name: "#{flavours.fetch(code).name} #{size}g", kind: "slab", flavour: flavours.fetch(code),
            size_g: Integer(size), price_cents: price, shopify_title: "#{title} - #{size}g", position: pos += 1
          )
        end
      end
      spec.fetch("others").each do |o|
        sku = Sku.find_or_initialize_by(code: o["code"])
        sku.update!(name: o["name"], kind: o["kind"], price_cents: o["price_cents"], box_size: o["box_size"],
                    shopify_title: o["shopify_title_prefix"] ? nil : o["name"],
                    shopify_title_prefix: o["shopify_title_prefix"], position: pos += 1)
        next unless o["components"]
        sku.components.destroy_all
        o["components"].each do |code, qty|
          sku.components.create!(component_sku: Sku.find_by!(code:), quantity: qty)
        end
      end
    end
  end
end
