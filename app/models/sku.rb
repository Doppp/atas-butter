class Sku < ApplicationRecord
  KINDS = %w[slab pack box beverage extra].freeze

  belongs_to :flavour, optional: true
  has_many :components, class_name: "SkuComponent", dependent: :destroy

  validates :code, :name, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :price_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :flavour, :size_g, presence: true, if: :slab?
  validates :box_size, presence: true, if: :box?

  default_scope { order(:position) }
  scope :slabs, -> { where(kind: "slab") }

  KINDS.each { |k| define_method(:"#{k}?") { kind == k } }

  # Slabs produced per unit of this SKU, as { slab_sku => quantity }.
  # Customisable boxes have no fixed contents, so their components come from the line item.
  def fixed_slabs
    return { self => 1 } if slab?
    return components.includes(:component_sku).to_h { |c| [ c.component_sku, c.quantity ] } if pack?
    {}
  end
end
