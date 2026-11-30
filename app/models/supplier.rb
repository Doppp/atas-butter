class Supplier < ApplicationRecord
  has_many :ingredients, dependent: :restrict_with_error
  validates :key, :name, presence: true
  validates :lead_time_days, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
