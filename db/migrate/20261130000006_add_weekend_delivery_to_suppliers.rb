class AddWeekendDeliveryToSuppliers < ActiveRecord::Migration[8.1]
  def change
    # Fresh dairy is delivered 7 days a week; other suppliers only on working days.
    add_column :suppliers, :delivers_weekends, :boolean, null: false, default: false
  end
end
