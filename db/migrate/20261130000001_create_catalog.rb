class CreateCatalog < ActiveRecord::Migration[8.1]
  def change
    create_table :suppliers do |t|
      t.string :key, null: false, index: { unique: true }
      t.string :name, null: false
      t.integer :lead_time_days, null: false, default: 1
      t.string :order_cutoff, null: false, default: "16:00"
      t.integer :min_order_cents, null: false, default: 0
      t.timestamps
    end

    create_table :ingredients do |t|
      t.string :key, null: false, index: { unique: true }
      t.string :name, null: false
      t.string :unit, null: false
      t.references :supplier, null: false, foreign_key: true
      t.string :needed_at, null: false            # production stage: ferment / flavour
      t.decimal :on_hand, precision: 12, scale: 3, null: false, default: 0
      t.decimal :pack_size, precision: 12, scale: 3, null: false
      t.string :pack_label
      t.integer :pack_price_cents, null: false, default: 0
      t.timestamps
    end

    create_table :flavours do |t|
      t.string :code, null: false, index: { unique: true }
      t.string :name, null: false
      t.string :base, null: false                 # salted / unsalted churn batch
      t.decimal :butter_ratio, precision: 14, scale: 12, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    create_table :recipe_ingredients do |t|
      t.references :flavour, null: false, foreign_key: true
      t.references :ingredient, null: false, foreign_key: true
      t.decimal :per_100g_butter, precision: 12, scale: 4, null: false
      t.timestamps
      t.index %i[flavour_id ingredient_id], unique: true
    end

    create_table :skus do |t|
      t.string :code, null: false, index: { unique: true }
      t.string :name, null: false
      t.string :kind, null: false                 # slab / pack / box / beverage / extra
      t.references :flavour, foreign_key: true
      t.integer :size_g
      t.integer :price_cents, null: false
      t.integer :box_size
      t.string :shopify_title, index: { unique: true }
      t.string :shopify_title_prefix
      t.integer :position, null: false, default: 0
      t.timestamps
    end

    create_table :sku_components do |t|
      t.references :sku, null: false, foreign_key: true
      t.references :component_sku, null: false, foreign_key: { to_table: :skus }
      t.integer :quantity, null: false
      t.timestamps
      t.index %i[sku_id component_sku_id], unique: true
    end
  end
end
