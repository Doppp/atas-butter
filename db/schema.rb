# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_01_000001) do
  create_table "agent_runs", force: :cascade do |t|
    t.string "task", null: false
    t.string "provider", null: false
    t.string "purpose", default: "live", null: false
    t.string "status", default: "queued", null: false
    t.string "subject_type"
    t.integer "subject_id"
    t.json "input", default: {}, null: false
    t.text "prompt"
    t.json "output"
    t.json "attempts", default: [], null: false
    t.json "notes", default: [], null: false
    t.integer "latency_ms"
    t.text "error"
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["subject_type", "subject_id"], name: "index_agent_runs_on_subject"
    t.index ["task", "status"], name: "index_agent_runs_on_task_and_status"
  end

  create_table "anomalies", force: :cascade do |t|
    t.string "kind", null: false
    t.string "severity", default: "medium", null: false
    t.string "fingerprint", null: false
    t.string "subject_type", null: false
    t.integer "subject_id", null: false
    t.date "delivery_date", null: false
    t.string "summary", null: false
    t.json "details", default: {}, null: false
    t.string "status", default: "open", null: false
    t.string "detected_by", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["fingerprint"], name: "index_anomalies_on_fingerprint", unique: true
    t.index ["subject_type", "subject_id"], name: "index_anomalies_on_subject"
  end

  create_table "butter_allocations", force: :cascade do |t|
    t.integer "butter_lot_id", null: false
    t.integer "production_week_id", null: false
    t.decimal "grams", precision: 12, scale: 3, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["butter_lot_id", "production_week_id"], name: "idx_on_butter_lot_id_production_week_id_fc938e3c91", unique: true
    t.index ["butter_lot_id"], name: "index_butter_allocations_on_butter_lot_id"
    t.index ["production_week_id"], name: "index_butter_allocations_on_production_week_id"
  end

  create_table "butter_lots", force: :cascade do |t|
    t.integer "production_week_id"
    t.date "churned_on", null: false
    t.date "usable_until", null: false
    t.decimal "initial_g", precision: 12, scale: 3, null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["production_week_id"], name: "index_butter_lots_on_production_week_id"
  end

  create_table "customers", force: :cascade do |t|
    t.string "name", null: false
    t.string "email", null: false
    t.string "phone"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "business", default: false, null: false
    t.index ["email"], name: "index_customers_on_email", unique: true
  end

  create_table "delivery_slots", force: :cascade do |t|
    t.date "date", null: false
    t.string "kind", null: false
    t.string "window", null: false
    t.integer "capacity_slabs", default: 250, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["date", "kind", "window"], name: "index_delivery_slots_on_date_and_kind_and_window", unique: true
  end

  create_table "delivery_zones", force: :cascade do |t|
    t.string "name", null: false
    t.integer "fee_cents", null: false
    t.json "prefixes", default: [], null: false
    t.boolean "default_zone", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "eval_runs", force: :cascade do |t|
    t.string "status", default: "running", null: false
    t.json "results", default: [], null: false
    t.json "summary", default: {}, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "flavours", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.string "base", null: false
    t.decimal "butter_ratio", precision: 14, scale: 12, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_flavours_on_code", unique: true
  end

  create_table "import_batches", force: :cascade do |t|
    t.string "source", null: false
    t.string "filename"
    t.integer "rows_count", default: 0, null: false
    t.integer "created_count", default: 0, null: false
    t.integer "skipped_count", default: 0, null: false
    t.json "row_errors", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "ingredients", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.string "unit", null: false
    t.integer "supplier_id", null: false
    t.string "needed_at", null: false
    t.decimal "on_hand", precision: 12, scale: 3, default: "0.0", null: false
    t.decimal "pack_size", precision: 12, scale: 3, null: false
    t.string "pack_label"
    t.integer "pack_price_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_ingredients_on_key", unique: true
    t.index ["supplier_id"], name: "index_ingredients_on_supplier_id"
  end

  create_table "line_item_components", force: :cascade do |t|
    t.integer "line_item_id", null: false
    t.integer "sku_id", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["line_item_id"], name: "index_line_item_components_on_line_item_id"
    t.index ["sku_id"], name: "index_line_item_components_on_sku_id"
  end

  create_table "line_items", force: :cascade do |t|
    t.integer "order_id", null: false
    t.integer "sku_id", null: false
    t.integer "quantity", null: false
    t.integer "unit_price_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id"], name: "index_line_items_on_order_id"
    t.index ["sku_id"], name: "index_line_items_on_sku_id"
  end

  create_table "messages", force: :cascade do |t|
    t.integer "order_id", null: false
    t.string "direction", default: "outbound", null: false
    t.string "kind", null: false
    t.string "channel", default: "email", null: false
    t.string "subject"
    t.text "body", null: false
    t.string "status", default: "draft", null: false
    t.integer "in_reply_to_id"
    t.datetime "sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["in_reply_to_id"], name: "index_messages_on_in_reply_to_id"
    t.index ["kind", "status"], name: "index_messages_on_kind_and_status"
    t.index ["order_id"], name: "index_messages_on_order_id"
  end

  create_table "orders", force: :cascade do |t|
    t.string "number", null: false
    t.string "channel", default: "shopify", null: false
    t.string "status", default: "pending_payment", null: false
    t.integer "customer_id", null: false
    t.integer "delivery_slot_id", null: false
    t.integer "import_batch_id"
    t.string "postcode"
    t.string "promo_code"
    t.integer "subtotal_cents", default: 0, null: false
    t.integer "discount_cents", default: 0, null: false
    t.integer "delivery_fee_cents", default: 0, null: false
    t.integer "total_cents", default: 0, null: false
    t.datetime "placed_at", null: false
    t.datetime "payment_due_at"
    t.datetime "paid_at"
    t.string "external_ref"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "promo_id"
    t.string "fulfilment", default: "delivery", null: false
    t.string "capacity_override_reason"
    t.index ["channel", "external_ref"], name: "index_orders_on_channel_and_external_ref", unique: true
    t.index ["customer_id"], name: "index_orders_on_customer_id"
    t.index ["delivery_slot_id"], name: "index_orders_on_delivery_slot_id"
    t.index ["import_batch_id"], name: "index_orders_on_import_batch_id"
    t.index ["number"], name: "index_orders_on_number", unique: true
    t.index ["promo_id"], name: "index_orders_on_promo_id"
    t.index ["status"], name: "index_orders_on_status"
  end

  create_table "production_weeks", force: :cascade do |t|
    t.date "delivery_date", null: false
    t.string "status", default: "draft", null: false
    t.json "plan", default: {}, null: false
    t.datetime "planned_at"
    t.datetime "approved_at"
    t.string "approved_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "buffer", default: {}, null: false
    t.index ["delivery_date"], name: "index_production_weeks_on_delivery_date", unique: true
  end

  create_table "promo_eligibilities", force: :cascade do |t|
    t.integer "promo_id", null: false
    t.string "email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["promo_id", "email"], name: "index_promo_eligibilities_on_promo_id_and_email", unique: true
    t.index ["promo_id"], name: "index_promo_eligibilities_on_promo_id"
  end

  create_table "promos", force: :cascade do |t|
    t.string "code", null: false
    t.string "discount_type", null: false
    t.decimal "percent_off", precision: 5, scale: 2
    t.integer "amount_off_cents"
    t.integer "per_customer_limit"
    t.integer "max_redemptions"
    t.boolean "whitelist_only", default: false, null: false
    t.date "starts_on"
    t.date "ends_on"
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_promos_on_code", unique: true
  end

  create_table "proposals", force: :cascade do |t|
    t.integer "agent_run_id", null: false
    t.string "kind", null: false
    t.string "subject_type", null: false
    t.integer "subject_id", null: false
    t.string "summary", null: false
    t.json "payload", default: {}, null: false
    t.string "status", default: "pending", null: false
    t.boolean "from_fallback", default: false, null: false
    t.string "decided_by"
    t.datetime "decided_at"
    t.text "rejection_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_run_id"], name: "index_proposals_on_agent_run_id"
    t.index ["status"], name: "index_proposals_on_status"
    t.index ["subject_type", "subject_id"], name: "index_proposals_on_subject"
  end

  create_table "recipe_ingredients", force: :cascade do |t|
    t.integer "flavour_id", null: false
    t.integer "ingredient_id", null: false
    t.decimal "per_100g_butter", precision: 12, scale: 4, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["flavour_id", "ingredient_id"], name: "index_recipe_ingredients_on_flavour_id_and_ingredient_id", unique: true
    t.index ["flavour_id"], name: "index_recipe_ingredients_on_flavour_id"
    t.index ["ingredient_id"], name: "index_recipe_ingredients_on_ingredient_id"
  end

  create_table "sku_components", force: :cascade do |t|
    t.integer "sku_id", null: false
    t.integer "component_sku_id", null: false
    t.integer "quantity", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["component_sku_id"], name: "index_sku_components_on_component_sku_id"
    t.index ["sku_id", "component_sku_id"], name: "index_sku_components_on_sku_id_and_component_sku_id", unique: true
    t.index ["sku_id"], name: "index_sku_components_on_sku_id"
  end

  create_table "skus", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.string "kind", null: false
    t.integer "flavour_id"
    t.integer "size_g"
    t.integer "price_cents", null: false
    t.integer "box_size"
    t.string "shopify_title"
    t.string "shopify_title_prefix"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_skus_on_code", unique: true
    t.index ["flavour_id"], name: "index_skus_on_flavour_id"
    t.index ["shopify_title"], name: "index_skus_on_shopify_title", unique: true
  end

  create_table "suppliers", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.integer "lead_time_days", default: 1, null: false
    t.string "order_cutoff", default: "16:00", null: false
    t.integer "min_order_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "delivers_weekends", default: false, null: false
    t.index ["key"], name: "index_suppliers_on_key", unique: true
  end

  add_foreign_key "butter_allocations", "butter_lots"
  add_foreign_key "butter_allocations", "production_weeks"
  add_foreign_key "butter_lots", "production_weeks"
  add_foreign_key "ingredients", "suppliers"
  add_foreign_key "line_item_components", "line_items"
  add_foreign_key "line_item_components", "skus"
  add_foreign_key "line_items", "orders"
  add_foreign_key "line_items", "skus"
  add_foreign_key "messages", "messages", column: "in_reply_to_id"
  add_foreign_key "messages", "orders"
  add_foreign_key "orders", "customers"
  add_foreign_key "orders", "delivery_slots"
  add_foreign_key "orders", "import_batches"
  add_foreign_key "orders", "promos"
  add_foreign_key "promo_eligibilities", "promos"
  add_foreign_key "proposals", "agent_runs"
  add_foreign_key "recipe_ingredients", "flavours"
  add_foreign_key "recipe_ingredients", "ingredients"
  add_foreign_key "sku_components", "skus"
  add_foreign_key "sku_components", "skus", column: "component_sku_id"
  add_foreign_key "skus", "flavours"
end
