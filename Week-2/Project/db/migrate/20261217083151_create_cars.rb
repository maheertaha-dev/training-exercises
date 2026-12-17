class CreateCars < ActiveRecord::Migration[8.1]
  def change
    create_table :cars do |t|
      t.string :make, null: false
      t.string :model, null: false
      t.decimal :price, precision: 12, scale: 2, null: false

      t.timestamps
    end
  end
end
