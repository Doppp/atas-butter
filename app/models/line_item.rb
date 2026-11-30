class LineItem < ApplicationRecord
  belongs_to :order
  belongs_to :sku
  has_many :components, class_name: "LineItemComponent", dependent: :destroy

  validates :quantity, numericality: { only_integer: true, greater_than: 0 }
  validate :box_components_match_box_size

  # Slabs to produce for this line, as { slab_sku => quantity }.
  def slab_requirements
    per_unit =
      if sku.box?
        components.includes(:sku).each_with_object(Hash.new(0)) { |c, h| h[c.sku] += c.quantity }
      else
        sku.fixed_slabs
      end
    per_unit.transform_values { |q| q * quantity }
  end

  private

  def box_components_match_box_size
    return unless sku&.box?
    total = components.sum(&:quantity)
    errors.add(:components, "must add up to #{sku.box_size} slabs (got #{total})") unless total == sku.box_size
  end
end
