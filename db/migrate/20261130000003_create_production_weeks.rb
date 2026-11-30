class CreateProductionWeeks < ActiveRecord::Migration[8.1]
  def change
    # One row per weekly production run, keyed by its delivery Friday.
    # `plan` is a snapshot of Production::Planner output at the time it was saved,
    # so an approved plan stays fixed even if orders change afterwards.
    create_table :production_weeks do |t|
      t.date :delivery_date, null: false, index: { unique: true }
      t.string :status, null: false, default: "draft"   # draft / approved / in_production / done
      t.json :plan, null: false, default: {}
      t.datetime :planned_at
      t.datetime :approved_at
      t.string :approved_by
      t.timestamps
    end
  end
end
