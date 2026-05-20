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

ActiveRecord::Schema[7.2].define(version: 0) do
  create_schema "auth"
  create_schema "extensions"
  create_schema "graphql"
  create_schema "graphql_public"
  create_schema "pgbouncer"
  create_schema "realtime"
  create_schema "storage"
  create_schema "vault"

  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_graphql"
  enable_extension "pg_stat_statements"
  enable_extension "pgcrypto"
  enable_extension "plpgsql"
  enable_extension "supabase_vault"
  enable_extension "uuid-ossp"

  create_table "admins", primary_key: "admin_id", id: :serial, force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "role", limit: 20, default: "staff", null: false
    t.check_constraint "role::text = ANY (ARRAY['superadmin'::character varying, 'staff'::character varying]::text[])", name: "admins_role_check"
  end

  create_table "bookings", primary_key: "booking_id", id: :serial, force: :cascade do |t|
    t.integer "student_id", null: false
    t.integer "schedule_id", null: false
    t.date "booking_date", null: false
    t.string "status", limit: 20, default: "pending", null: false
    t.text "notes"
    t.datetime "created_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.datetime "updated_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.index ["schedule_id"], name: "idx_bookings_schedule_id"
    t.index ["status"], name: "idx_bookings_status"
    t.index ["student_id"], name: "idx_bookings_student_id"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'confirmed'::character varying, 'cancelled'::character varying]::text[])", name: "bookings_status_check"
    t.unique_constraint ["student_id", "schedule_id"], name: "bookings_student_id_schedule_id_key"
  end

  create_table "instructors", primary_key: "instructor_id", id: :serial, force: :cascade do |t|
    t.string "name", limit: 100, null: false
    t.string "availability", limit: 20, default: "available", null: false
    t.datetime "created_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.check_constraint "availability::text = ANY (ARRAY['available'::character varying, 'unavailable'::character varying]::text[])", name: "instructors_availability_check"
  end

  create_table "progress", primary_key: "progress_id", id: :serial, force: :cascade do |t|
    t.integer "student_id", null: false
    t.integer "attendance", default: 0, null: false
    t.integer "completed_classes", default: 0, null: false
    t.float "performance_score", default: 0.0, null: false
    t.datetime "updated_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.index ["student_id"], name: "idx_progress_student_id"
    t.unique_constraint ["student_id"], name: "progress_student_id_key"
  end

  create_table "schedules", primary_key: "schedule_id", id: :serial, force: :cascade do |t|
    t.integer "instructor_id", null: false
    t.date "schedule_date", null: false
    t.time "time_slot", null: false
    t.string "class_type", limit: 20, null: false
    t.boolean "is_available", default: true, null: false
    t.datetime "created_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.index ["instructor_id"], name: "idx_schedules_instructor_id"
    t.index ["schedule_date"], name: "idx_schedules_date"
    t.check_constraint "class_type::text = ANY (ARRAY['car'::character varying, 'motorcycle'::character varying, 'commercial'::character varying]::text[])", name: "schedules_class_type_check"
    t.unique_constraint ["instructor_id", "schedule_date", "time_slot"], name: "schedules_instructor_id_schedule_date_time_slot_key"
  end

  create_table "student_profile", primary_key: "profile_id", id: :serial, force: :cascade do |t|
    t.integer "student_id", null: false
    t.string "name", limit: 100, null: false
    t.string "email", limit: 150, null: false
    t.string "phone", limit: 20, null: false
    t.datetime "updated_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }

    t.unique_constraint ["email"], name: "student_profile_email_key"
    t.unique_constraint ["student_id"], name: "student_profile_student_id_key"
  end

  create_table "students", primary_key: "student_id", id: :serial, force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "license_type", limit: 20, null: false
    t.datetime "enrolled_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.index ["user_id"], name: "idx_students_user_id"
    t.check_constraint "license_type::text = ANY (ARRAY['car'::character varying, 'motorcycle'::character varying, 'commercial'::character varying]::text[])", name: "students_license_type_check"
  end

  create_table "users", primary_key: "user_id", id: :serial, force: :cascade do |t|
    t.string "username", limit: 50, null: false
    t.string "password", limit: 255, null: false
    t.datetime "created_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }
    t.datetime "updated_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }

    t.unique_constraint ["username"], name: "users_username_key"
  end

  add_foreign_key "admins", "users", primary_key: "user_id", name: "admins_user_id_fkey", on_delete: :cascade
  add_foreign_key "bookings", "schedules", primary_key: "schedule_id", name: "bookings_schedule_id_fkey", on_delete: :cascade
  add_foreign_key "bookings", "students", primary_key: "student_id", name: "bookings_student_id_fkey", on_delete: :cascade
  add_foreign_key "progress", "students", primary_key: "student_id", name: "progress_student_id_fkey", on_delete: :cascade
  add_foreign_key "schedules", "instructors", primary_key: "instructor_id", name: "schedules_instructor_id_fkey", on_delete: :cascade
  add_foreign_key "student_profile", "students", primary_key: "student_id", name: "student_profile_student_id_fkey", on_delete: :cascade
  add_foreign_key "students", "users", primary_key: "user_id", name: "students_user_id_fkey", on_delete: :cascade
end
