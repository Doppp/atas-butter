class LineItemComponent < ApplicationRecord
  belongs_to :line_item
  belongs_to :sku
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
end
