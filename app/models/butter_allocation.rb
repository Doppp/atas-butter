class ButterAllocation < ApplicationRecord
  belongs_to :butter_lot
  belongs_to :production_week
  validates :grams, numericality: { greater_than: 0 }
end
