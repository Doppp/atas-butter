class SkuComponent < ApplicationRecord
  belongs_to :sku
  belongs_to :component_sku, class_name: "Sku"
  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validate :component_is_slab

  private

  def component_is_slab
    errors.add(:component_sku, "must be a slab") unless component_sku&.slab?
  end
end
