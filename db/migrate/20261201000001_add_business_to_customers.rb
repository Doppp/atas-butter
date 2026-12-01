class AddBusinessToCustomers < ActiveRecord::Migration[8.1]
  def change
    # Business customers (cafes, restaurants) aren't private individuals, so their names aren't masked.
    add_column :customers, :business, :boolean, null: false, default: false
  end
end
