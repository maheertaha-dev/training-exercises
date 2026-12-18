class CreateTables < ActiveRecord::Migration[8.1]
  def change
    create_table :dealers do |t|
      t.string :name, null: false

      t.timestamps
    end

    create_table :users do |t|
      t.references :dealer, null: false, foreign_key: true
      t.string :email, null: false, index: { unique: true }
      # bcrypt hash of the password. The password itself is never stored.
      t.string :password_digest, null: false

      t.timestamps
    end

    create_table :cars do |t|
      t.references :dealer, null: false, foreign_key: true
      t.string :make, null: false
      t.string :model, null: false
      t.decimal :price, precision: 12, scale: 2, null: false
      t.string :status, null: false, default: "available"

      t.timestamps
    end

    create_table :offers do |t|
      t.references :car, null: false, foreign_key: true
      t.decimal :amount, precision: 12, scale: 2, null: false
      t.string :status, null: false, default: "pending"

      t.timestamps
    end

    create_table :orders do |t|
      # unique: one offer can only ever make one order. The database enforces it,
      # so even two requests at the same moment can't both create one.
      t.references :offer, null: false, foreign_key: true, index: { unique: true }
      t.references :car, null: false, foreign_key: true
      t.decimal :amount, precision: 12, scale: 2, null: false

      t.timestamps
    end
  end
end
