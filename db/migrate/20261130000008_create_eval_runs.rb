class CreateEvalRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :eval_runs do |t|
      t.string :status, null: false, default: "running"   # running / finished / failed
      t.json :results, null: false, default: []
      t.json :summary, null: false, default: {}
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end
  end
end
