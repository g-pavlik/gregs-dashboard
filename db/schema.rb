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

ActiveRecord::Schema[8.1].define(version: 2026_05_18_120000) do
  create_table "accounts", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "github_avatar_url"
    t.string "github_token"
    t.string "github_uid"
    t.string "github_username"
    t.string "gitlab_avatar_url"
    t.string "gitlab_token"
    t.string "gitlab_uid"
    t.string "gitlab_username"
    t.datetime "updated_at", null: false
    t.index ["github_uid"], name: "index_accounts_on_github_uid", unique: true
    t.index ["gitlab_uid"], name: "index_accounts_on_gitlab_uid", unique: true
  end

  create_table "api_tokens", force: :cascade do |t|
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "last_used_at"
    t.string "last_used_ip"
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "token_prefix", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_api_tokens_on_account_id"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
  end

  create_table "hook_events", force: :cascade do |t|
    t.integer "account_id", null: false
    t.text "actions"
    t.datetime "created_at", null: false
    t.string "hook_type", null: false
    t.integer "project_id"
    t.text "raw_payload"
    t.string "source_ip"
    t.string "status", null: false
    t.index ["account_id", "created_at"], name: "index_hook_events_on_account_id_and_created_at"
    t.index ["account_id"], name: "index_hook_events_on_account_id"
    t.index ["project_id"], name: "index_hook_events_on_project_id"
  end

  create_table "projects", force: :cascade do |t|
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.string "forge"
    t.string "github_repo"
    t.string "main_branch"
    t.string "path"
    t.datetime "updated_at", null: false
    t.boolean "visible", default: true, null: false
    t.string "webhook_secret"
    t.index ["account_id", "github_repo"], name: "index_projects_on_account_github_repo", unique: true, where: "github_repo IS NOT NULL"
    t.index ["account_id"], name: "index_projects_on_account_id"
  end

  create_table "work_item_branches", force: :cascade do |t|
    t.string "branch_name", null: false
    t.datetime "created_at", null: false
    t.string "gh_pr_base_branch"
    t.text "gh_pr_checks_failed"
    t.string "gh_pr_checks_state"
    t.integer "gh_pr_number"
    t.string "gh_pr_review_decision"
    t.integer "gh_pr_review_thread_count"
    t.string "gh_pr_state"
    t.datetime "last_synced_at"
    t.integer "project_id", null: false
    t.string "tmux_session"
    t.datetime "updated_at", null: false
    t.integer "work_item_id", null: false
    t.string "worktree_path"
    t.index ["project_id", "branch_name"], name: "index_work_item_branches_on_project_id_and_branch_name"
    t.index ["project_id"], name: "index_work_item_branches_on_project_id"
    t.index ["work_item_id", "branch_name"], name: "index_work_item_branches_on_work_item_id_and_branch_name", unique: true
    t.index ["work_item_id"], name: "index_work_item_branches_on_work_item_id"
  end

  create_table "work_items", force: :cascade do |t|
    t.string "ancestry"
    t.boolean "archived", default: false
    t.datetime "created_at", null: false
    t.integer "gh_issue_number"
    t.string "gh_issue_state"
    t.integer "importance_score", default: 0, null: false
    t.integer "priority_position"
    t.integer "project_id", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["ancestry"], name: "index_work_items_on_ancestry"
    t.index ["project_id"], name: "index_work_items_on_project_id"
  end

  add_foreign_key "api_tokens", "accounts"
  add_foreign_key "hook_events", "accounts"
  add_foreign_key "hook_events", "projects"
  add_foreign_key "projects", "accounts"
  add_foreign_key "work_item_branches", "projects"
  add_foreign_key "work_item_branches", "work_items"
  add_foreign_key "work_items", "projects"
end
