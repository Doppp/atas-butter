class CreatePricing < ActiveRecord::Migration[8.1]
  def change
    # Delivery fee tiers by postcode prefix (original "Postcode" tab).
    create_table :delivery_zones do |t|
      t.string :name, null: false
      t.integer :fee_cents, null: false
      t.json :prefixes, null: false, default: []
      t.boolean :default_zone, null: false, default: false
      t.timestamps
    end

    # Promo type is explicit (the original used the sign of one number).
    create_table :promos do |t|
      t.string :code, null: false, index: { unique: true }
      t.string :discount_type, null: false          # percent / fixed
      t.decimal :percent_off, precision: 5, scale: 2 # e.g. 10.0 = 10% off
      t.integer :amount_off_cents
      t.integer :per_customer_limit                 # nil = unlimited
      t.integer :max_redemptions                    # nil = unlimited
      t.boolean :whitelist_only, null: false, default: false
      t.date :starts_on
      t.date :ends_on
      t.string :description
      t.timestamps
    end

    create_table :promo_eligibilities do |t|
      t.references :promo, null: false, foreign_key: true
      t.string :email, null: false
      t.timestamps
      t.index %i[promo_id email], unique: true
    end

    add_reference :orders, :promo, foreign_key: true
    add_column :orders, :fulfilment, :string, null: false, default: "delivery"
    # Set when an order was knowingly accepted beyond capacity (manual/B2B only).
    add_column :orders, :capacity_override_reason, :string
  end
end
