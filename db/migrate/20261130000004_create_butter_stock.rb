class CreateButterStock < ActiveRecord::Migration[8.1]
  def change
    # Raw (plain) butter available for future weeks: a week's leftover after
    # churning, or opening stock entered by hand (no source week).
    create_table :butter_lots do |t|
      t.references :production_week, foreign_key: true   # the week that produced it
      t.date :churned_on, null: false
      t.date :usable_until, null: false
      t.decimal :initial_g, precision: 12, scale: 3, null: false
      t.string :note
      t.timestamps
    end

    # Butter taken from a lot by an approved week's plan.
    create_table :butter_allocations do |t|
      t.references :butter_lot, null: false, foreign_key: true
      t.references :production_week, null: false, foreign_key: true
      t.decimal :grams, precision: 12, scale: 3, null: false
      t.timestamps
      t.index %i[butter_lot_id production_week_id], unique: true
    end
  end
end
