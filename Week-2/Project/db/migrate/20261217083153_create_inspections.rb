class CreateInspections < ActiveRecord::Migration[8.1]
  def change
    create_table :inspections do |t|
      # Adds car_id with NOT NULL, a foreign key to cars, and an index.
      t.references :car, null: false, foreign_key: true
      t.string :inspector_name, null: false
      t.string :status, null: false
      t.integer :mileage, null: false
      t.text :notes

      t.timestamps
    end
  end
end
