module Production
  # The Butter Calculator as code: grams of plain butter and ingredient amounts
  # for a quantity of one slab SKU.
  #
  #   butter_g        = quantity × slab size × flavour.butter_ratio
  #   ingredient_amt  = butter_g / 100 × recipe.per_100g_butter
  class BillOfMaterials
    Line = Data.define(:sku, :quantity, :butter_g, :ingredients) # ingredients: { Ingredient => BigDecimal }

    def self.for(sku, quantity)
      raise ArgumentError, "#{sku.code} is not a slab" unless sku.slab?
      flavour = sku.flavour
      butter_g = BigDecimal(quantity) * sku.size_g * flavour.butter_ratio
      ingredients = flavour.recipe_ingredients.includes(:ingredient).to_h do |ri|
        [ ri.ingredient, butter_g / 100 * ri.per_100g_butter ]
      end
      Line.new(sku:, quantity:, butter_g:, ingredients:)
    end
  end
end
