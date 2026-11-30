class CreateAgentTables < ActiveRecord::Migration[8.1]
  def change
    # One row per agent invocation: everything needed to audit it later.
    create_table :agent_runs do |t|
      t.string :task, null: false                 # production_plan / customer_message / anomaly_scan
      t.string :provider, null: false
      t.string :purpose, null: false, default: "live"   # live / eval
      t.string :status, null: false, default: "queued"  # queued / running / succeeded / fallback / failed
      t.references :subject, polymorphic: true
      t.json :input, null: false, default: {}     # context passed to the provider
      t.text :prompt
      t.json :output                               # final accepted (or fallback) output
      t.json :attempts, null: false, default: []   # per attempt: latency, fault, raw, errors
      t.json :notes, null: false, default: []      # e.g. findings rejected/added by rules
      t.integer :latency_ms
      t.text :error
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
      t.index %i[task status]
    end

    create_table :proposals do |t|
      t.references :agent_run, null: false, foreign_key: true
      t.string :kind, null: false                 # production_plan / message / anomaly_action
      t.references :subject, polymorphic: true, null: false
      t.string :summary, null: false
      t.json :payload, null: false, default: {}
      t.string :status, null: false, default: "pending"  # pending / approved / rejected / superseded
      t.boolean :from_fallback, null: false, default: false
      t.string :decided_by
      t.datetime :decided_at
      t.text :rejection_reason
      t.timestamps
      t.index :status
    end

    create_table :messages do |t|
      t.references :order, null: false, foreign_key: true
      t.string :direction, null: false, default: "outbound"   # outbound / inbound
      t.string :kind, null: false   # confirmation / reminder / payment_chaser / delivery_issue_reply / customer_issue
      t.string :channel, null: false, default: "email"
      t.string :subject
      t.text :body, null: false
      t.string :status, null: false, default: "draft"         # draft / approved / sent / rejected / received
      t.references :in_reply_to, foreign_key: { to_table: :messages }
      t.datetime :sent_at
      t.timestamps
      t.index %i[kind status]
    end

    create_table :anomalies do |t|
      t.string :kind, null: false
      t.string :severity, null: false, default: "medium"
      t.string :fingerprint, null: false, index: { unique: true }
      t.references :subject, polymorphic: true, null: false
      t.date :delivery_date, null: false
      t.string :summary, null: false
      t.json :details, null: false, default: {}
      t.string :status, null: false, default: "open"          # open / resolved / dismissed
      t.string :detected_by, null: false                      # agent / rules
      t.timestamps
    end

    add_column :production_weeks, :buffer, :json, null: false, default: {}
  end
end
