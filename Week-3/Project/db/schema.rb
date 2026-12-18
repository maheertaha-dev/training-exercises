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

ActiveRecord::Schema[8.1].define(version: 2026_12_17_120005) do
  create_table "cars", force: :cascade do |t|
    t.integer "dealer_id", null: false
    t.string "make", null: false
    t.string "model", null: false
    t.decimal "price", precision: 12, scale: 2, null: false
    t.string "status", default: "available", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["dealer_id"], name: "index_cars_on_dealer_id"
  end

  create_table "dealers", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "offers", force: :cascade do |t|
    t.integer "car_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.string "status", default: "pending", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["car_id"], name: "index_offers_on_car_id"
  end

  create_table "orders", force: :cascade do |t|
    t.integer "offer_id", null: false
    t.integer "car_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["car_id"], name: "index_orders_on_car_id"
    t.index ["offer_id"], name: "index_orders_on_offer_id", unique: true
  end

  create_table "users", force: :cascade do |t|
    t.integer "dealer_id", null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["dealer_id"], name: "index_users_on_dealer_id"
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  add_foreign_key "cars", "dealers"
  add_foreign_key "offers", "cars"
  add_foreign_key "orders", "cars"
  add_foreign_key "orders", "offers"
  add_foreign_key "users", "dealers"
end
