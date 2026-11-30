class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :customers do |t|
      t.string :name, null: false
      t.string :email, null: false, index: { unique: true }
      t.string :phone
      t.timestamps
    end

    create_table :delivery_slots do |t|
      t.date :date, null: false
      t.string :kind, null: false                 # delivery / pickup
      t.string :window, null: false               # "14:00-19:00"
      t.integer :capacity_slabs, null: false, default: 250
      t.timestamps
      t.index %i[date kind window], unique: true
    end

    create_table :import_batches do |t|
      t.string :source, null: false               # shopify_csv / shopify_json / sample
      t.string :filename
      t.integer :rows_count, null: false, default: 0
      t.integer :created_count, null: false, default: 0
      t.integer :skipped_count, null: false, default: 0
      t.json :row_errors, null: false, default: []
      t.timestamps
    end

    create_table :orders do |t|
      t.string :number, null: false, index: { unique: true }
      t.string :channel, null: false, default: "shopify"
      t.string :status, null: false, default: "pending_payment"
      t.references :customer, null: false, foreign_key: true
      t.references :delivery_slot, null: false, foreign_key: true
      t.references :import_batch, foreign_key: true
      t.string :postcode
      t.string :promo_code
      t.integer :subtotal_cents, null: false, default: 0
      t.integer :discount_cents, null: false, default: 0
      t.integer :delivery_fee_cents, null: false, default: 0
      t.integer :total_cents, null: false, default: 0
      t.datetime :placed_at, null: false
      t.datetime :payment_due_at
      t.datetime :paid_at
      t.string :external_ref
      t.timestamps
      t.index %i[channel external_ref], unique: true
      t.index :status
    end

    create_table :line_items do |t|
      t.references :order, null: false, foreign_key: true
      t.references :sku, null: false, foreign_key: true
      t.integer :quantity, null: false
      t.integer :unit_price_cents, null: false, default: 0
      t.timestamps
    end

    # Flavours chosen for a customisable box (per single box; multiplied by line quantity).
    create_table :line_item_components do |t|
      t.references :line_item, null: false, foreign_key: true
      t.references :sku, null: false, foreign_key: true
      t.integer :quantity, null: false
      t.timestamps
    end
  end
end
