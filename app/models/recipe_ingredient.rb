class RecipeIngredient < ApplicationRecord
  belongs_to :flavour
  belongs_to :ingredient
  validates :per_100g_butter, numericality: { greater_than: 0 }
end
