class Flavour < ApplicationRecord
  BASES = %w[salted unsalted].freeze

  has_many :recipe_ingredients, dependent: :destroy
  has_many :ingredients, through: :recipe_ingredients
  has_many :skus, dependent: :restrict_with_error

  validates :code, :name, presence: true
  validates :base, inclusion: { in: BASES }
  validates :butter_ratio, numericality: { greater_than: 0, less_than_or_equal_to: 1 }

  default_scope { order(:position) }
end
