class Ingredient < ApplicationRecord
  STAGES = %w[ferment flavour].freeze

  belongs_to :supplier
  has_many :recipe_ingredients, dependent: :restrict_with_error

  validates :key, :name, :unit, presence: true
  validates :needed_at, inclusion: { in: STAGES }
  validates :pack_size, numericality: { greater_than: 0 }
end
