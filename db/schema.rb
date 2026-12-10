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

ActiveRecord::Schema[8.1].define(version: 2026_12_10_011510) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "citext"
  enable_extension "pg_catalog.plpgsql"
  enable_extension "pg_trgm"

  create_table "account_addresses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "city", limit: 100
    t.bigint "country_id"
    t.datetime "created_at", null: false
    t.string "postal_code", limit: 20
    t.string "state", limit: 100
    t.string "street_address", limit: 200
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_addresses_on_account_id", unique: true
    t.index ["country_id"], name: "index_account_addresses_on_country_id"
  end

  create_table "account_invitations", force: :cascade do |t|
    t.datetime "accepted_at"
    t.datetime "created_at", null: false
    t.string "delivery_error_code"
    t.string "delivery_status"
    t.string "email", null: false
    t.datetime "expires_at", null: false
    t.bigint "invited_by_id"
    t.datetime "last_delivery_attempt_at"
    t.string "provider_message_id"
    t.datetime "revoked_at"
    t.bigint "revoked_by_id"
    t.datetime "sent_at"
    t.string "status", default: "pending", null: false
    t.string "token_digest", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["invited_by_id"], name: "index_account_invitations_on_invited_by_id"
    t.index ["revoked_by_id"], name: "index_account_invitations_on_revoked_by_id"
    t.index ["status"], name: "index_account_invitations_on_status"
    t.index ["token_digest"], name: "index_account_invitations_on_token_digest", unique: true
    t.index ["user_id", "created_at"], name: "index_account_invitations_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_account_invitations_on_user_id"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'sent'::character varying, 'accepted'::character varying, 'revoked'::character varying]::text[])", name: "account_invitations_status_check"
  end

  create_table "accounts", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.date "date_of_birth"
    t.string "first_name", limit: 80
    t.string "last_name", limit: 80
    t.string "phone", limit: 40
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_accounts_on_user_id", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.bigint "record_id", null: false
    t.string "record_type", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.string "content_type"
    t.datetime "created_at", null: false
    t.string "filename", null: false
    t.string "key", null: false
    t.text "metadata"
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "addresses", force: :cascade do |t|
    t.string "city"
    t.bigint "country_id", null: false
    t.datetime "created_at", null: false
    t.string "postal_code"
    t.bigint "producer_id", null: false
    t.string "state"
    t.string "street_address"
    t.datetime "updated_at", null: false
    t.index ["country_id"], name: "index_addresses_on_country_id"
    t.index ["producer_id"], name: "index_addresses_on_producer_id", unique: true
  end

  create_table "analytics_events", force: :cascade do |t|
    t.boolean "accepted", default: false, null: false
    t.datetime "created_at", null: false
    t.string "identity", limit: 128, null: false
    t.string "referrer", limit: 500
    t.string "rejection_reason", limit: 32
    t.string "source", limit: 32
    t.datetime "updated_at", null: false
    t.bigint "viewable_id", null: false
    t.string "viewable_type", limit: 32, null: false
    t.timestamptz "viewed_at", null: false
    t.string "viewport", limit: 32
    t.string "visitor_key", limit: 64
    t.index ["accepted", "rejection_reason"], name: "idx_analytics_events_rejection_reason", where: "(accepted = false)"
    t.index ["accepted"], name: "idx_analytics_events_accepted", where: "(accepted = true)"
    t.index ["identity", "viewed_at"], name: "idx_analytics_events_identity_time"
    t.index ["viewable_type", "viewable_id", "identity", "viewed_at"], name: "idx_analytics_events_dedup", unique: true, where: "(accepted = true)"
    t.index ["viewable_type", "viewable_id", "viewed_at"], name: "idx_analytics_events_content_time"
    t.index ["viewable_type", "viewable_id"], name: "idx_analytics_events_viewable"
    t.check_constraint "identity::text ~ '^(account:\\d+|visitor:([0-9a-f-]{36}|erased-[0-9a-f-]+))$'::text", name: "ck_analytics_events_identity_format"
    t.check_constraint "viewable_id > 0", name: "ck_analytics_events_viewable_id_positive"
    t.check_constraint "viewable_type::text = ANY (ARRAY['Article'::character varying::text, 'Review'::character varying::text, 'Wine'::character varying::text])", name: "ck_analytics_events_viewable_type"
  end

  create_table "app_settings", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "key", null: false
    t.datetime "updated_at", null: false
    t.text "value"
    t.index ["key"], name: "index_app_settings_on_key", unique: true
  end

  create_table "article_categories", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.bigint "category_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["article_id", "category_id"], name: "index_article_categories_on_article_id_and_category_id", unique: true
    t.index ["article_id"], name: "index_article_categories_on_article_id"
    t.index ["category_id"], name: "index_article_categories_on_category_id"
  end

  create_table "article_producers", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.datetime "created_at", null: false
    t.bigint "producer_id", null: false
    t.datetime "updated_at", null: false
    t.index ["article_id", "producer_id"], name: "index_article_producers_on_article_id_and_producer_id", unique: true
    t.index ["article_id"], name: "index_article_producers_on_article_id"
    t.index ["producer_id"], name: "index_article_producers_on_producer_id"
  end

  create_table "article_project_notebooks", force: :cascade do |t|
    t.bigint "article_project_vintage_id", null: false
    t.text "content"
    t.datetime "created_at", null: false
    t.integer "lock_version", default: 0, null: false
    t.integer "position", default: 0, null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.index ["article_project_vintage_id", "position"], name: "index_article_project_notebooks_on_vintage_and_position"
    t.index ["article_project_vintage_id"], name: "index_article_project_notebooks_on_article_project_vintage_id"
  end

  create_table "article_project_producers", force: :cascade do |t|
    t.bigint "article_project_id", null: false
    t.boolean "contacted", default: false, null: false
    t.datetime "created_at", null: false
    t.text "notes"
    t.bigint "producer_id", null: false
    t.boolean "request_confirmed", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["article_project_id", "producer_id"], name: "idx_on_article_project_id_producer_id_13ae085302", unique: true
    t.index ["article_project_id"], name: "index_article_project_producers_on_article_project_id"
    t.index ["producer_id"], name: "index_article_project_producers_on_producer_id"
  end

  create_table "article_project_reviews", force: :cascade do |t|
    t.bigint "article_project_id", null: false
    t.datetime "created_at", null: false
    t.bigint "review_id", null: false
    t.datetime "updated_at", null: false
    t.index ["article_project_id", "review_id"], name: "idx_on_article_project_id_review_id_84789c05da", unique: true
    t.index ["article_project_id"], name: "index_article_project_reviews_on_article_project_id"
    t.index ["review_id"], name: "index_article_project_reviews_on_review_id"
  end

  create_table "article_project_vintages", force: :cascade do |t|
    t.bigint "article_project_id", null: false
    t.string "bottle_condition", default: "not_assessed", null: false
    t.datetime "created_at", null: false
    t.date "date_received"
    t.text "notes"
    t.boolean "received", default: false, null: false
    t.boolean "requested", default: false, null: false
    t.boolean "selected", default: false, null: false
    t.boolean "tasted", default: false, null: false
    t.datetime "updated_at", null: false
    t.bigint "vintage_id", null: false
    t.index ["article_project_id", "vintage_id"], name: "idx_on_article_project_id_vintage_id_6f891d7b7e", unique: true
    t.index ["article_project_id"], name: "index_article_project_vintages_on_article_project_id"
    t.index ["vintage_id"], name: "index_article_project_vintages_on_vintage_id"
  end

  create_table "article_projects", force: :cascade do |t|
    t.bigint "article_id"
    t.datetime "created_at", null: false
    t.bigint "created_by_id", null: false
    t.date "deadline"
    t.text "description"
    t.string "drafting_status", default: "not_initiated", null: false
    t.string "editor_email"
    t.string "editor_name"
    t.integer "lock_version", default: 0, null: false
    t.string "name", null: false
    t.string "project_status", default: "initiated", null: false
    t.string "publication"
    t.integer "target_word_count"
    t.datetime "updated_at", null: false
    t.index ["article_id"], name: "index_article_projects_on_article_id", unique: true
    t.index ["created_by_id"], name: "index_article_projects_on_created_by_id"
    t.index ["deadline"], name: "index_article_projects_on_deadline"
    t.index ["project_status"], name: "index_article_projects_on_project_status"
  end

  create_table "article_reviews", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.datetime "created_at", null: false
    t.bigint "review_id", null: false
    t.string "status", default: "draft", null: false
    t.datetime "updated_at", null: false
    t.index ["article_id", "review_id"], name: "index_article_reviews_on_article_id_and_review_id", unique: true
    t.index ["article_id"], name: "index_article_reviews_on_article_id"
    t.index ["review_id"], name: "index_article_reviews_on_review_id"
  end

  create_table "article_tags", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.datetime "created_at", null: false
    t.bigint "tag_id", null: false
    t.datetime "updated_at", null: false
    t.index ["article_id", "tag_id"], name: "index_article_tags_on_article_id_and_tag_id", unique: true
    t.index ["article_id"], name: "index_article_tags_on_article_id"
    t.index ["tag_id"], name: "index_article_tags_on_tag_id"
  end

  create_table "article_vintages", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "vintage_id", null: false
    t.index ["article_id", "vintage_id"], name: "index_article_vintages_on_article_id_and_vintage_id", unique: true
    t.index ["article_id"], name: "index_article_vintages_on_article_id"
    t.index ["vintage_id"], name: "index_article_vintages_on_vintage_id"
  end

  create_table "articles", force: :cascade do |t|
    t.text "abstract"
    t.text "body"
    t.bigint "category_id"
    t.datetime "created_at", null: false
    t.date "deadline"
    t.integer "likes_count", default: 0, null: false
    t.datetime "published_at"
    t.tsvector "searchable"
    t.string "slug", null: false
    t.string "source", limit: 32, default: "manual", null: false
    t.string "status", default: "draft", null: false
    t.string "title", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["body"], name: "index_articles_on_body_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["category_id"], name: "index_articles_on_category_id"
    t.index ["searchable"], name: "index_articles_on_searchable", using: :gin
    t.index ["slug"], name: "index_articles_on_slug", unique: true
    t.index ["source"], name: "index_articles_on_source"
    t.index ["status"], name: "index_articles_on_status"
    t.index ["title"], name: "index_articles_on_title_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["user_id"], name: "index_articles_on_user_id"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying, 'archived'::character varying]::text[])", name: "articles_status_check"
  end

  create_table "billing_customers", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "provider", null: false
    t.string "provider_customer_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["provider", "provider_customer_id"], name: "index_billing_customers_on_provider_and_provider_customer_id", unique: true
    t.index ["user_id", "provider"], name: "index_billing_customers_on_user_id_and_provider", unique: true
    t.index ["user_id"], name: "index_billing_customers_on_user_id"
  end

  create_table "billing_events", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "event_type"
    t.jsonb "payload", default: {}
    t.datetime "processed_at"
    t.string "provider", null: false
    t.string "provider_event_id", null: false
    t.datetime "updated_at", null: false
    t.index ["processed_at"], name: "index_billing_events_on_processed_at", where: "(processed_at IS NULL)"
    t.index ["provider", "provider_event_id"], name: "index_billing_events_on_provider_and_provider_event_id", unique: true
  end

  create_table "categories", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "for_article", default: false, null: false
    t.boolean "for_review", default: false, null: false
    t.boolean "for_wine", default: false, null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.integer "sort_order_article"
    t.integer "sort_order_review"
    t.integer "sort_order_wine"
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_categories_on_name", unique: true
    t.index ["slug"], name: "index_categories_on_slug", unique: true
  end

  create_table "comments", force: :cascade do |t|
    t.text "body", null: false
    t.string "client_operation_id"
    t.bigint "commentable_id", null: false
    t.string "commentable_type", null: false
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.bigint "parent_id"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["commentable_type", "commentable_id"], name: "index_comments_on_commentable"
    t.index ["parent_id"], name: "index_comments_on_parent_id"
    t.index ["user_id", "client_operation_id"], name: "index_comments_on_user_and_client_operation", unique: true, where: "(client_operation_id IS NOT NULL)"
    t.index ["user_id"], name: "index_comments_on_user_id"
  end

  create_table "contact_messages", force: :cascade do |t|
    t.datetime "archived_at"
    t.string "contact_type", limit: 32, null: false
    t.datetime "created_at", null: false
    t.string "email", limit: 254, null: false
    t.text "message", null: false
    t.string "name", limit: 120, null: false
    t.datetime "read_at"
    t.string "status", limit: 16, default: "unread", null: false
    t.string "subject", limit: 180, null: false
    t.datetime "updated_at", null: false
    t.index ["contact_type"], name: "index_contact_messages_on_contact_type"
    t.index ["created_at"], name: "index_contact_messages_on_created_at"
    t.index ["status", "created_at"], name: "index_contact_messages_on_status_and_created_at"
    t.index ["status"], name: "index_contact_messages_on_status"
  end

  create_table "countries", force: :cascade do |t|
    t.string "code"
    t.string "continent"
    t.datetime "created_at", null: false
    t.string "flag_emoji"
    t.boolean "is_wine_country", default: false, null: false
    t.string "name"
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_countries_on_code", unique: true
    t.index ["name"], name: "index_countries_on_name", unique: true
    t.index ["slug"], name: "index_countries_on_slug", unique: true
  end

  create_table "follows", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "followable_id", null: false
    t.string "followable_type", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["followable_type", "followable_id", "user_id"], name: "index_follows_on_followable_and_user"
    t.index ["user_id", "followable_type", "followable_id"], name: "index_follows_on_user_and_followable", unique: true
    t.index ["user_id"], name: "index_follows_on_user_id"
    t.check_constraint "followable_type::text = ANY (ARRAY['Producer'::character varying, 'Wine'::character varying, 'Review'::character varying, 'Article'::character varying]::text[])", name: "follows_followable_type_check"
  end

  create_table "grape_regions", force: :cascade do |t|
    t.bigint "grape_id", null: false
    t.bigint "region_id", null: false
    t.index ["grape_id", "region_id"], name: "index_grape_regions_on_grape_id_and_region_id", unique: true
    t.index ["region_id"], name: "index_grape_regions_on_region_id"
  end

  create_table "grapes", force: :cascade do |t|
    t.string "color"
    t.bigint "country_id"
    t.datetime "created_at", null: false
    t.boolean "is_blending_grape", default: false, null: false
    t.text "main_regions", default: [], array: true
    t.string "name", null: false
    t.text "notes", default: [], array: true
    t.string "origin_country"
    t.integer "relevance"
    t.text "serving"
    t.string "slug", null: false
    t.text "synonyms", default: [], array: true
    t.datetime "updated_at", null: false
    t.index ["country_id"], name: "index_grapes_on_country_id"
    t.index ["name"], name: "index_grapes_on_name", unique: true
    t.index ["slug"], name: "index_grapes_on_slug", unique: true
  end

  create_table "images", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "imageable_id", null: false
    t.string "imageable_type", null: false
    t.integer "position", default: 0, null: false
    t.boolean "primary", default: false, null: false
    t.datetime "updated_at", null: false
    t.index ["imageable_type", "imageable_id", "position"], name: "index_images_on_imageable_and_position"
    t.index ["imageable_type", "imageable_id"], name: "index_images_on_imageable_type_and_imageable_id"
  end

  create_table "jwt_denylists", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "exp", null: false
    t.string "jti", null: false
    t.datetime "updated_at", null: false
    t.index ["jti"], name: "index_jwt_denylists_on_jti"
  end

  create_table "likes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "likeable_id", null: false
    t.string "likeable_type", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["likeable_type", "likeable_id"], name: "index_likes_on_likeable"
    t.index ["user_id", "likeable_type", "likeable_id"], name: "index_likes_on_user_and_likeable", unique: true
    t.index ["user_id"], name: "index_likes_on_user_id"
  end

  create_table "log_objects", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "log_id", null: false
    t.bigint "object_id", null: false
    t.string "object_label"
    t.string "object_type", null: false
    t.datetime "updated_at", null: false
    t.index ["log_id"], name: "index_log_objects_on_log_id"
    t.index ["object_type", "object_id"], name: "index_log_objects_on_object_type_and_object_id"
  end

  create_table "logs", force: :cascade do |t|
    t.string "action", null: false
    t.datetime "created_at", null: false
    t.string "description", null: false
    t.bigint "impersonated_user_id"
    t.string "ip_address"
    t.string "method"
    t.string "path"
    t.string "request_id"
    t.integer "status"
    t.datetime "updated_at", null: false
    t.text "user_agent"
    t.bigint "user_id"
    t.index ["action"], name: "index_logs_on_action"
    t.index ["created_at"], name: "index_logs_on_created_at"
    t.index ["impersonated_user_id"], name: "index_logs_on_impersonated_user_id"
    t.index ["method"], name: "index_logs_on_method"
    t.index ["request_id"], name: "index_logs_on_request_id"
    t.index ["status"], name: "index_logs_on_status"
    t.index ["user_id"], name: "index_logs_on_user_id"
  end

  create_table "newsletter_consent_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.string "consent_version", limit: 20
    t.datetime "created_at", null: false
    t.timestamptz "event_timestamp", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.string "event_type", limit: 30, null: false
    t.jsonb "evidence_metadata"
    t.bigint "newsletter_subscription_id", null: false
    t.string "source", limit: 30, null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_newsletter_consent_events_on_actor_id"
    t.index ["event_timestamp"], name: "index_newsletter_consent_events_on_event_timestamp"
    t.index ["event_type"], name: "index_newsletter_consent_events_on_event_type"
    t.index ["newsletter_subscription_id"], name: "index_newsletter_consent_events_on_newsletter_subscription_id"
    t.check_constraint "event_type::text = ANY (ARRAY['subscribed'::character varying, 'confirmed'::character varying, 'unsubscribed'::character varying, 'resubscribed'::character varying, 'suppressed'::character varying, 'admin_action'::character varying]::text[])", name: "newsletter_consent_events_event_type_check"
    t.check_constraint "source::text = ANY (ARRAY['public_form'::character varying, 'signup'::character varying, 'account_settings'::character varying, 'admin_import'::character varying, 'admin_manual'::character varying, 'provider_webhook'::character varying, 'confirmation_email'::character varying, 'unsubscribe_link'::character varying, 'admin_action'::character varying]::text[])", name: "newsletter_consent_events_source_check"
  end

  create_table "newsletter_subscriptions", force: :cascade do |t|
    t.timestamptz "confirmation_sent_at"
    t.string "confirmation_token_digest", limit: 64
    t.timestamptz "confirmed_at"
    t.timestamptz "consented_at"
    t.datetime "created_at", null: false
    t.citext "email", null: false
    t.timestamptz "last_subscribed_at"
    t.timestamptz "last_synced_at"
    t.string "source", limit: 30, null: false
    t.string "status", limit: 20, default: "pending", null: false
    t.string "sync_status", default: "never_synced", null: false
    t.string "unsubscribe_token_digest", limit: 64
    t.timestamptz "unsubscribed_at"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["confirmation_token_digest"], name: "index_newsletter_subscriptions_on_confirmation_token_digest"
    t.index ["email"], name: "index_newsletter_subscriptions_on_email", unique: true
    t.index ["status"], name: "index_newsletter_subscriptions_on_eligible_status", where: "((status)::text = ANY ((ARRAY['subscribed'::character varying, 'pending'::character varying])::text[]))"
    t.index ["sync_status"], name: "index_newsletter_subscriptions_on_sync_status"
    t.index ["unsubscribe_token_digest"], name: "index_newsletter_subscriptions_on_unsubscribe_token_digest"
    t.index ["user_id"], name: "index_newsletter_subscriptions_on_user_id"
    t.check_constraint "source::text = ANY (ARRAY['public_form'::character varying, 'signup'::character varying, 'account_settings'::character varying, 'admin_import'::character varying, 'admin_manual'::character varying]::text[])", name: "newsletter_subscriptions_source_check"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'subscribed'::character varying, 'unsubscribed'::character varying, 'suppressed'::character varying]::text[])", name: "newsletter_subscriptions_status_check"
    t.check_constraint "sync_status::text = ANY (ARRAY['never_synced'::character varying, 'synced'::character varying, 'failed'::character varying, 'pending'::character varying]::text[])", name: "newsletter_subscriptions_sync_status_check"
  end

  create_table "notification_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.jsonb "affected_targets", default: [], null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "created_at", null: false
    t.string "event_type", null: false
    t.datetime "failed_at"
    t.string "idempotency_key", null: false
    t.text "last_error"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "processed_at"
    t.datetime "processing_started_at"
    t.bigint "subject_id", null: false
    t.string "subject_type", null: false
    t.datetime "updated_at", null: false
    t.index ["actor_id"], name: "index_notification_events_on_actor_id"
    t.index ["idempotency_key"], name: "index_notification_events_on_idempotency_key", unique: true
    t.index ["processed_at"], name: "index_notification_events_pending", where: "((processed_at IS NULL) AND (failed_at IS NULL))"
    t.index ["subject_type", "subject_id"], name: "index_notification_events_on_subject_type_and_subject_id"
  end

  create_table "notification_preferences", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "digest_cadence", default: "none", null: false
    t.text "digest_last_error"
    t.datetime "digest_last_error_at"
    t.datetime "digest_last_sent_at"
    t.boolean "follow_email", default: false, null: false
    t.boolean "follow_in_app", default: true, null: false
    t.boolean "push_enabled", default: false, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["user_id"], name: "index_notification_preferences_on_user_id", unique: true
    t.check_constraint "digest_cadence::text = ANY (ARRAY['none'::character varying, 'daily'::character varying, 'weekly'::character varying]::text[])", name: "notification_preferences_digest_cadence_check"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "actor_id"
    t.bigint "contact_message_id"
    t.datetime "created_at", null: false
    t.datetime "delivered_at"
    t.datetime "failed_at"
    t.text "message"
    t.bigint "notifiable_id"
    t.string "notifiable_type"
    t.bigint "notification_event_id"
    t.string "notification_type", limit: 64, null: false
    t.datetime "read_at"
    t.bigint "recipient_id", null: false
    t.date "scheduled_date"
    t.datetime "sent_at"
    t.string "target_label"
    t.string "target_path"
    t.datetime "updated_at", null: false
    t.bigint "wine_package_id"
    t.index ["actor_id"], name: "index_notifications_on_actor_id"
    t.index ["contact_message_id"], name: "index_notifications_on_contact_message_id"
    t.index ["failed_at"], name: "index_notifications_on_failed_at"
    t.index ["notifiable_type", "notifiable_id"], name: "index_notifications_on_notifiable_type_and_notifiable_id"
    t.index ["notification_event_id"], name: "index_notifications_on_notification_event_id"
    t.index ["recipient_id", "contact_message_id", "notification_type"], name: "index_notifications_on_recipient_and_contact_message", unique: true, where: "(contact_message_id IS NOT NULL)"
    t.index ["recipient_id", "notification_event_id"], name: "index_notifications_on_recipient_and_event", unique: true, where: "(notification_event_id IS NOT NULL)"
    t.index ["recipient_id", "read_at"], name: "index_notifications_on_recipient_id_and_read_at"
    t.index ["recipient_id"], name: "index_notifications_on_recipient_id"
    t.index ["wine_package_id", "notification_type", "scheduled_date", "recipient_id"], name: "index_notifications_on_package_type_date_recipient", unique: true, where: "(wine_package_id IS NOT NULL)"
    t.index ["wine_package_id"], name: "index_notifications_on_wine_package_id"
  end

  create_table "producer_grapes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "grape_id", null: false
    t.bigint "producer_id", null: false
    t.datetime "updated_at", null: false
    t.index ["grape_id"], name: "index_producer_grapes_on_grape_id"
    t.index ["producer_id", "grape_id"], name: "index_producer_grapes_on_producer_id_and_grape_id", unique: true
    t.index ["producer_id"], name: "index_producer_grapes_on_producer_id"
  end

  create_table "producer_memberships", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "created_by_id"
    t.string "membership_type", null: false
    t.bigint "producer_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["created_by_id"], name: "index_producer_memberships_on_created_by_id"
    t.index ["producer_id"], name: "index_producer_memberships_on_producer_id"
    t.index ["user_id", "producer_id"], name: "index_producer_memberships_on_user_id_and_producer_id", unique: true
    t.index ["user_id"], name: "index_producer_memberships_on_user_id"
    t.check_constraint "membership_type::text = ANY (ARRAY['owner'::character varying, 'manager'::character varying, 'contributor'::character varying]::text[])", name: "chk_membership_type"
  end

  create_table "producer_regions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "producer_id", null: false
    t.bigint "region_id", null: false
    t.datetime "updated_at", null: false
    t.index ["producer_id", "region_id"], name: "index_producer_regions_on_producer_id_and_region_id", unique: true
    t.index ["producer_id"], name: "index_producer_regions_on_producer_id"
    t.index ["region_id"], name: "index_producer_regions_on_region_id"
  end

  create_table "producers", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.bigint "country_id", null: false
    t.datetime "created_at", null: false
    t.text "description"
    t.string "email"
    t.string "facebook"
    t.integer "founded_year"
    t.string "instagram"
    t.string "legal_name"
    t.string "name"
    t.string "phone"
    t.integer "producer_type", default: 0, null: false
    t.string "slug"
    t.datetime "updated_at", null: false
    t.string "website"
    t.index ["country_id"], name: "index_producers_on_country_id"
    t.index ["name"], name: "index_producers_on_name", unique: true
    t.index ["slug"], name: "index_producers_on_slug", unique: true
  end

  create_table "push_subscriptions", force: :cascade do |t|
    t.string "auth", null: false
    t.datetime "created_at", null: false
    t.text "endpoint", null: false
    t.datetime "last_used_at"
    t.string "p256dh", null: false
    t.datetime "updated_at", null: false
    t.string "user_agent"
    t.bigint "user_id", null: false
    t.index ["endpoint"], name: "index_push_subscriptions_on_endpoint", unique: true
    t.index ["user_id"], name: "index_push_subscriptions_on_user_id"
  end

  create_table "regions", force: :cascade do |t|
    t.bigint "country_id", null: false
    t.datetime "created_at", null: false
    t.boolean "is_appellation", default: false, null: false
    t.boolean "is_state", default: false, null: false
    t.string "name", null: false
    t.bigint "parent_id"
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["country_id"], name: "index_regions_on_country_id"
    t.index ["name", "parent_id"], name: "index_regions_on_name_and_parent_id"
    t.index ["parent_id"], name: "index_regions_on_parent_id"
    t.index ["slug"], name: "index_regions_on_slug", unique: true
  end

  create_table "review_categories", force: :cascade do |t|
    t.bigint "category_id", null: false
    t.datetime "created_at", null: false
    t.bigint "review_id", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id"], name: "index_review_categories_on_category_id"
    t.index ["review_id", "category_id"], name: "index_review_categories_on_review_id_and_category_id", unique: true
    t.index ["review_id"], name: "index_review_categories_on_review_id"
  end

  create_table "reviews", force: :cascade do |t|
    t.bigint "category_id"
    t.text "comment"
    t.datetime "created_at", null: false
    t.date "deadline"
    t.integer "drink_from"
    t.boolean "drink_plus", default: false, null: false
    t.integer "drink_to"
    t.integer "likes_count", default: 0, null: false
    t.datetime "published_at"
    t.decimal "score", precision: 5, scale: 2
    t.tsvector "searchable"
    t.string "slug", null: false
    t.string "source", limit: 32, default: "manual", null: false
    t.string "status", default: "draft", null: false
    t.string "title"
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.bigint "vintage_id", null: false
    t.index ["category_id"], name: "index_reviews_on_category_id"
    t.index ["comment"], name: "index_reviews_on_comment_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["searchable"], name: "index_reviews_on_searchable", using: :gin
    t.index ["slug"], name: "index_reviews_on_slug", unique: true
    t.index ["source"], name: "index_reviews_on_source"
    t.index ["status"], name: "index_reviews_on_status"
    t.index ["title"], name: "index_reviews_on_title_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["user_id"], name: "index_reviews_on_user_id"
    t.index ["vintage_id"], name: "index_reviews_on_vintage_id"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'published'::character varying, 'archived'::character varying]::text[])", name: "reviews_status_check"
  end

  create_table "roles", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_roles_on_name", unique: true
  end

  create_table "shipment_tracking_events", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "event_at"
    t.string "external_id", limit: 128
    t.string "location", limit: 255
    t.text "message"
    t.jsonb "raw_data", default: {}, null: false
    t.string "status", limit: 64, null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_package_id", null: false
    t.index ["wine_package_id", "event_at"], name: "index_shipment_tracking_events_on_wine_package_id_and_event_at"
    t.index ["wine_package_id", "external_id"], name: "index_shipment_tracking_events_on_package_and_external_id", unique: true
    t.index ["wine_package_id"], name: "index_shipment_tracking_events_on_wine_package_id"
  end

  create_table "shipment_trackings", force: :cascade do |t|
    t.string "carrier", limit: 64
    t.datetime "created_at", null: false
    t.datetime "delivered_at"
    t.date "dispatch_date"
    t.datetime "estimated_delivery_at"
    t.string "number", limit: 128
    t.integer "parcel_count"
    t.string "provider", limit: 64, default: "manual", null: false
    t.string "status", limit: 64
    t.datetime "status_updated_at"
    t.datetime "updated_at", null: false
    t.string "url", limit: 500
    t.bigint "wine_package_id", null: false
    t.index ["number"], name: "index_shipment_trackings_on_number"
    t.index ["wine_package_id"], name: "index_shipment_trackings_on_wine_package_id", unique: true
  end

  create_table "solid_cable_messages", force: :cascade do |t|
    t.binary "channel", null: false
    t.bigint "channel_hash", null: false
    t.datetime "created_at", null: false
    t.binary "payload", null: false
    t.index ["channel"], name: "index_solid_cable_messages_on_channel"
    t.index ["channel_hash"], name: "index_solid_cable_messages_on_channel_hash"
    t.index ["created_at"], name: "index_solid_cable_messages_on_created_at"
  end

  create_table "solid_cache_entries", force: :cascade do |t|
    t.integer "byte_size", null: false
    t.datetime "created_at", null: false
    t.binary "key", null: false
    t.bigint "key_hash", null: false
    t.binary "value", null: false
    t.index ["byte_size"], name: "index_solid_cache_entries_on_byte_size"
    t.index ["key_hash", "byte_size"], name: "index_solid_cache_entries_on_key_hash_and_byte_size"
    t.index ["key_hash"], name: "index_solid_cache_entries_on_key_hash", unique: true
  end

  create_table "solid_queue_batch_executions", force: :cascade do |t|
    t.bigint "batch_id", null: false
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.index ["batch_id"], name: "index_solid_queue_batch_executions_on_batch_id"
    t.index ["job_id"], name: "index_solid_queue_batch_executions_on_job_id", unique: true
  end

  create_table "solid_queue_batches", force: :cascade do |t|
    t.string "active_job_batch_id"
    t.integer "completed_jobs", default: 0, null: false
    t.datetime "created_at", null: false
    t.string "description"
    t.datetime "enqueued_at"
    t.datetime "failed_at"
    t.integer "failed_jobs", default: 0, null: false
    t.datetime "finished_at"
    t.text "metadata"
    t.text "on_failure"
    t.text "on_finish"
    t.text "on_success"
    t.integer "total_jobs", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["active_job_batch_id"], name: "index_solid_queue_batches_on_active_job_batch_id", unique: true
    t.index ["finished_at"], name: "index_solid_queue_batches_on_finished_at"
  end

  create_table "solid_queue_blocked_executions", force: :cascade do |t|
    t.string "concurrency_key", null: false
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["concurrency_key", "priority", "job_id"], name: "index_solid_queue_blocked_executions_for_release"
    t.index ["expires_at", "concurrency_key"], name: "index_solid_queue_blocked_executions_for_maintenance"
    t.index ["job_id"], name: "index_solid_queue_blocked_executions_on_job_id", unique: true
  end

  create_table "solid_queue_claimed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.bigint "process_id"
    t.index ["job_id"], name: "index_solid_queue_claimed_executions_on_job_id", unique: true
    t.index ["process_id", "job_id"], name: "index_solid_queue_claimed_executions_on_process_id_and_job_id"
  end

  create_table "solid_queue_failed_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "error"
    t.bigint "job_id", null: false
    t.index ["job_id"], name: "index_solid_queue_failed_executions_on_job_id", unique: true
  end

  create_table "solid_queue_jobs", force: :cascade do |t|
    t.string "active_job_id"
    t.text "arguments"
    t.bigint "batch_id"
    t.string "class_name", null: false
    t.string "concurrency_key"
    t.datetime "created_at", null: false
    t.datetime "finished_at"
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at"
    t.datetime "updated_at", null: false
    t.index ["active_job_id"], name: "index_solid_queue_jobs_on_active_job_id"
    t.index ["batch_id"], name: "index_solid_queue_jobs_on_batch_id"
    t.index ["class_name"], name: "index_solid_queue_jobs_on_class_name"
    t.index ["finished_at"], name: "index_solid_queue_jobs_on_finished_at"
    t.index ["queue_name", "finished_at"], name: "index_solid_queue_jobs_for_filtering"
    t.index ["scheduled_at", "finished_at"], name: "index_solid_queue_jobs_for_alerting"
  end

  create_table "solid_queue_pauses", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "queue_name", null: false
    t.index ["queue_name"], name: "index_solid_queue_pauses_on_queue_name", unique: true
  end

  create_table "solid_queue_processes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "hostname"
    t.string "kind", null: false
    t.datetime "last_heartbeat_at", null: false
    t.text "metadata"
    t.string "name", null: false
    t.integer "pid", null: false
    t.bigint "supervisor_id"
    t.index ["last_heartbeat_at"], name: "index_solid_queue_processes_on_last_heartbeat_at"
    t.index ["name", "supervisor_id"], name: "index_solid_queue_processes_on_name_and_supervisor_id", unique: true
    t.index ["supervisor_id"], name: "index_solid_queue_processes_on_supervisor_id"
  end

  create_table "solid_queue_ready_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.index ["job_id"], name: "index_solid_queue_ready_executions_on_job_id", unique: true
    t.index ["priority", "job_id"], name: "index_solid_queue_poll_all"
    t.index ["queue_name", "priority", "job_id"], name: "index_solid_queue_poll_by_queue"
  end

  create_table "solid_queue_recurring_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.datetime "run_at", null: false
    t.string "task_key", null: false
    t.index ["job_id"], name: "index_solid_queue_recurring_executions_on_job_id", unique: true
    t.index ["task_key", "run_at"], name: "index_solid_queue_recurring_executions_on_task_key_and_run_at", unique: true
  end

  create_table "solid_queue_recurring_tasks", force: :cascade do |t|
    t.text "arguments"
    t.string "class_name"
    t.string "command", limit: 2048
    t.datetime "created_at", null: false
    t.text "description"
    t.string "key", null: false
    t.integer "priority", default: 0
    t.string "queue_name"
    t.string "schedule", null: false
    t.boolean "static", default: true, null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_solid_queue_recurring_tasks_on_key", unique: true
    t.index ["static"], name: "index_solid_queue_recurring_tasks_on_static"
  end

  create_table "solid_queue_scheduled_executions", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "job_id", null: false
    t.integer "priority", default: 0, null: false
    t.string "queue_name", null: false
    t.datetime "scheduled_at", null: false
    t.index ["job_id"], name: "index_solid_queue_scheduled_executions_on_job_id", unique: true
    t.index ["scheduled_at", "priority", "job_id"], name: "index_solid_queue_dispatch_all"
  end

  create_table "solid_queue_semaphores", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "expires_at", null: false
    t.string "key", null: false
    t.datetime "updated_at", null: false
    t.integer "value", default: 1, null: false
    t.index ["expires_at"], name: "index_solid_queue_semaphores_on_expires_at"
    t.index ["key", "value"], name: "index_solid_queue_semaphores_on_key_and_value"
    t.index ["key"], name: "index_solid_queue_semaphores_on_key", unique: true
  end

  create_table "subscription_billing_prices", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.integer "amount_cents"
    t.string "billing_interval", default: "year", null: false
    t.datetime "created_at", null: false
    t.string "currency", default: "AUD", null: false
    t.string "provider", null: false
    t.string "provider_price_id"
    t.string "provider_product_id"
    t.bigint "subscription_id", null: false
    t.datetime "updated_at", null: false
    t.index ["provider", "provider_price_id"], name: "idx_on_provider_provider_price_id_b753013e4c", unique: true
    t.index ["subscription_id", "provider"], name: "idx_on_subscription_id_provider_4ac4f5f044", unique: true
    t.index ["subscription_id"], name: "index_subscription_billing_prices_on_subscription_id"
    t.check_constraint "amount_cents IS NULL OR amount_cents >= 0", name: "subscription_billing_prices_amount_cents_nonnegative"
  end

  create_table "subscription_changes", force: :cascade do |t|
    t.integer "amount_cents"
    t.string "billing_provider"
    t.string "change_type", null: false
    t.datetime "created_at", null: false
    t.string "currency"
    t.datetime "effective_at"
    t.bigint "from_subscription_id"
    t.string "idempotency_key"
    t.string "provider_invoice_id"
    t.string "provider_subscription_id"
    t.string "status", default: "pending", null: false
    t.bigint "to_subscription_id"
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.bigint "user_subscription_id"
    t.index ["provider_invoice_id"], name: "index_subscription_changes_on_invoice_id", unique: true, where: "(provider_invoice_id IS NOT NULL)"
    t.index ["user_id", "idempotency_key"], name: "index_subscription_changes_on_user_idempotency", unique: true, where: "(idempotency_key IS NOT NULL)"
    t.index ["user_id"], name: "index_subscription_changes_on_user_id"
    t.index ["user_subscription_id"], name: "index_subscription_changes_on_user_subscription_id"
    t.check_constraint "amount_cents IS NULL OR amount_cents >= 0", name: "subscription_changes_amount_cents_nonnegative"
    t.check_constraint "change_type::text = ANY (ARRAY['upgrade'::character varying, 'downgrade'::character varying, 'same'::character varying, 'renewal'::character varying, 'cancellation'::character varying, 'checkout'::character varying]::text[])", name: "subscription_changes_change_type_check"
  end

  create_table "subscription_features", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "description"
    t.string "name", null: false
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_subscription_features_on_slug", unique: true
  end

  create_table "subscription_subscription_features", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "position", default: 0, null: false
    t.bigint "subscription_feature_id", null: false
    t.bigint "subscription_id", null: false
    t.datetime "updated_at", null: false
    t.index ["subscription_feature_id"], name: "idx_on_subscription_feature_id_3c98fc1405"
    t.index ["subscription_id", "subscription_feature_id"], name: "index_sub_sub_features_on_sub_and_feature", unique: true
    t.index ["subscription_id"], name: "index_subscription_subscription_features_on_subscription_id"
  end

  create_table "subscriptions", force: :cascade do |t|
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.string "currency", default: "AUD", null: false
    t.text "description"
    t.boolean "is_default", default: false, null: false
    t.integer "monthly_price_cents"
    t.string "name", null: false
    t.boolean "popular", default: false, null: false
    t.integer "position", default: 0, null: false
    t.integer "rank", default: 0, null: false
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.boolean "visible", default: true, null: false
    t.integer "yearly_price_cents"
    t.index ["is_default"], name: "index_subscriptions_on_is_default", unique: true, where: "(is_default = true)"
    t.index ["name"], name: "index_subscriptions_on_name", unique: true
    t.index ["rank"], name: "index_subscriptions_on_rank"
    t.index ["slug"], name: "index_subscriptions_on_slug", unique: true
  end

  create_table "tags", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_tags_on_name", unique: true
    t.index ["slug"], name: "index_tags_on_slug", unique: true
  end

  create_table "taste_parameters", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.text "help"
    t.string "label"
    t.string "label_1", null: false
    t.string "label_2", null: false
    t.string "label_3", null: false
    t.string "label_4", null: false
    t.string "label_5", null: false
    t.string "slug"
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_taste_parameters_on_slug", unique: true
  end

  create_table "trade_idempotency_keys", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "key_digest", null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_package_id", null: false
    t.index ["key_digest"], name: "index_trade_idempotency_keys_on_key_digest", unique: true
    t.index ["wine_package_id"], name: "index_trade_idempotency_keys_on_wine_package_id"
  end

  create_table "user_identities", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", limit: 255
    t.string "provider", limit: 32, null: false
    t.string "provider_uid", limit: 255, null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["provider", "provider_uid"], name: "index_user_identities_on_provider_and_provider_uid", unique: true
    t.index ["user_id", "provider"], name: "index_user_identities_on_user_id_and_provider", unique: true
    t.index ["user_id"], name: "index_user_identities_on_user_id"
  end

  create_table "user_roles", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "role_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["role_id"], name: "index_user_roles_on_role_id"
    t.index ["user_id", "role_id"], name: "index_user_roles_on_user_id_and_role_id", unique: true
    t.index ["user_id"], name: "index_user_roles_on_user_id"
  end

  create_table "user_subscriptions", force: :cascade do |t|
    t.string "billing_provider", default: "manual", null: false
    t.datetime "cancelled_at"
    t.datetime "created_at", null: false
    t.datetime "current_period_end"
    t.datetime "current_period_start"
    t.datetime "ended_at"
    t.string "provider_subscription_id"
    t.datetime "started_at", null: false
    t.string "status", default: "active", null: false
    t.bigint "subscription_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id", null: false
    t.index ["subscription_id"], name: "index_user_subscriptions_on_subscription_id"
    t.index ["user_id", "status"], name: "index_user_subscriptions_on_user_id_and_status"
    t.index ["user_id"], name: "index_user_subscriptions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "account_status", default: "active", null: false
    t.boolean "analytics_opt_out", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "deleted_at"
    t.string "email"
    t.datetime "email_verification_sent_at"
    t.string "email_verification_token_digest"
    t.datetime "email_verified_at"
    t.string "encrypted_password", default: "", null: false
    t.datetime "remember_created_at"
    t.datetime "reset_password_sent_at"
    t.string "reset_password_token"
    t.bigint "subscription_id"
    t.datetime "updated_at", null: false
    t.index "lower((email)::text)", name: "index_users_on_lower_email", unique: true
    t.index ["account_status"], name: "index_users_on_account_status"
    t.index ["analytics_opt_out"], name: "idx_users_analytics_opt_out", where: "(analytics_opt_out = true)"
    t.index ["deleted_at"], name: "index_users_on_deleted_at"
    t.index ["email_verification_token_digest"], name: "index_users_on_email_verification_token_digest"
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["subscription_id"], name: "index_users_on_subscription_id"
    t.check_constraint "account_status::text = 'unclaimed'::text OR email IS NOT NULL", name: "users_email_required_when_claimed"
    t.check_constraint "account_status::text = ANY (ARRAY['unclaimed'::character varying, 'active'::character varying, 'suspended'::character varying]::text[])", name: "users_account_status_check"
  end

  create_table "vintages", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "no_vintage", default: false, null: false
    t.integer "price_cents"
    t.text "prompt"
    t.datetime "updated_at", null: false
    t.bigint "wine_id"
    t.integer "year", null: false
    t.index ["wine_id"], name: "index_vintages_on_wine_id"
    t.check_constraint "price_cents IS NULL OR price_cents >= 0", name: "vintages_price_cents_nonnegative"
  end

  create_table "wine_categories", force: :cascade do |t|
    t.bigint "category_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_id", null: false
    t.index ["category_id"], name: "index_wine_categories_on_category_id"
    t.index ["wine_id", "category_id"], name: "index_wine_categories_on_wine_id_and_category_id", unique: true
    t.index ["wine_id"], name: "index_wine_categories_on_wine_id"
  end

  create_table "wine_grapes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "grape_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_id", null: false
    t.index ["grape_id"], name: "index_wine_grapes_on_grape_id"
    t.index ["wine_id", "grape_id"], name: "index_wine_grapes_on_wine_id_and_grape_id", unique: true
    t.index ["wine_id"], name: "index_wine_grapes_on_wine_id"
  end

  create_table "wine_package_attachments", force: :cascade do |t|
    t.string "attachment_type", default: "other", null: false
    t.string "caption"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "uploaded_by_id", null: false
    t.string "visibility", default: "shared", null: false
    t.bigint "wine_package_id", null: false
    t.bigint "wine_package_item_id"
    t.index ["uploaded_by_id"], name: "index_wine_package_attachments_on_uploaded_by_id"
    t.index ["wine_package_id", "attachment_type"], name: "idx_on_wine_package_id_attachment_type_34ccea2d07"
    t.index ["wine_package_id"], name: "index_wine_package_attachments_on_wine_package_id"
    t.index ["wine_package_item_id"], name: "index_wine_package_attachments_on_wine_package_item_id"
  end

  create_table "wine_package_events", force: :cascade do |t|
    t.bigint "actor_id"
    t.datetime "created_at", null: false
    t.string "description"
    t.string "event_type", null: false
    t.string "idempotency_key"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.datetime "updated_at", null: false
    t.string "visibility", default: "shared", null: false
    t.bigint "wine_package_id", null: false
    t.index ["actor_id"], name: "index_wine_package_events_on_actor_id"
    t.index ["wine_package_id", "idempotency_key"], name: "idx_on_wine_package_id_idempotency_key_154572622a", unique: true, where: "(idempotency_key IS NOT NULL)"
    t.index ["wine_package_id", "occurred_at"], name: "index_wine_package_events_on_wine_package_id_and_occurred_at"
    t.index ["wine_package_id"], name: "index_wine_package_events_on_wine_package_id"
  end

  create_table "wine_package_invoices", force: :cascade do |t|
    t.integer "billable_bottle_count"
    t.string "cancellation_reason", limit: 255
    t.datetime "created_at", null: false
    t.string "currency", limit: 8, default: "EUR", null: false
    t.datetime "due_at"
    t.integer "email_send_count", default: 0, null: false
    t.datetime "email_sent_at"
    t.string "invoice_number", null: false
    t.datetime "issued_at"
    t.jsonb "items", default: [], null: false
    t.text "notes"
    t.datetime "paid_at"
    t.string "payment_source", limit: 16, default: "stripe", null: false
    t.datetime "recorded_at"
    t.bigint "recorded_by_id"
    t.datetime "reminder_sent_at"
    t.string "status", limit: 32, default: "draft", null: false
    t.string "stripe_checkout_session_id"
    t.string "stripe_payment_intent_id"
    t.jsonb "stripe_payment_metadata"
    t.decimal "subtotal", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "tax", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "unit_fee", precision: 10, scale: 2
    t.datetime "updated_at", null: false
    t.bigint "wine_package_id", null: false
    t.bigint "wine_package_quote_id"
    t.index ["email_sent_at"], name: "index_wine_package_invoices_on_email_sent_at"
    t.index ["invoice_number"], name: "index_wine_package_invoices_on_invoice_number", unique: true
    t.index ["payment_source"], name: "index_wine_package_invoices_on_payment_source"
    t.index ["recorded_by_id"], name: "index_wine_package_invoices_on_recorded_by_id"
    t.index ["status"], name: "index_wine_package_invoices_on_status"
    t.index ["stripe_checkout_session_id"], name: "index_wine_package_invoices_on_stripe_checkout_session_id"
    t.index ["wine_package_id"], name: "index_wine_package_invoices_on_wine_package_id"
    t.index ["wine_package_quote_id"], name: "index_wine_package_invoices_on_wine_package_quote_id"
  end

  create_table "wine_package_items", force: :cascade do |t|
    t.bigint "catalogue_wine_id"
    t.string "condition", limit: 64
    t.datetime "created_at", null: false
    t.string "item_status", limit: 32, default: "pending", null: false
    t.text "notes"
    t.integer "proposed_vintage_year"
    t.string "proposed_wine_name", limit: 255
    t.integer "quantity", default: 1, null: false
    t.datetime "received_at"
    t.text "received_notes"
    t.bigint "review_id"
    t.boolean "review_requested", default: false, null: false
    t.decimal "snapshot_abv", precision: 4, scale: 1
    t.string "snapshot_appellation", limit: 128
    t.string "snapshot_closure_type", limit: 64
    t.string "snapshot_grape_varieties", limit: 255
    t.string "snapshot_region", limit: 128
    t.decimal "snapshot_retail_price", precision: 10, scale: 2
    t.boolean "snapshot_sample_available", default: false, null: false
    t.integer "snapshot_sample_quantity"
    t.text "snapshot_tasting_notes"
    t.string "snapshot_technical_sheet_url", limit: 500
    t.decimal "snapshot_trade_price", precision: 10, scale: 2
    t.string "snapshot_vintage_label", limit: 8
    t.integer "snapshot_volume_ml"
    t.datetime "updated_at", null: false
    t.bigint "vintage_id"
    t.bigint "wine_package_id", null: false
    t.index ["catalogue_wine_id"], name: "index_wine_package_items_on_catalogue_wine_id"
    t.index ["item_status"], name: "index_wine_package_items_on_item_status"
    t.index ["review_id"], name: "index_wine_package_items_on_review_id"
    t.index ["vintage_id"], name: "index_wine_package_items_on_vintage_id"
    t.index ["wine_package_id"], name: "index_wine_package_items_on_wine_package_id"
    t.check_constraint "item_status::text = ANY (ARRAY['pending'::character varying, 'approved'::character varying, 'rejected'::character varying, 'information_requested'::character varying, 'matched'::character varying, 'shipped'::character varying, 'received'::character varying]::text[])", name: "wine_package_items_item_status_check"
    t.check_constraint "quantity > 0", name: "wine_package_items_quantity_positive"
  end

  create_table "wine_package_messages", force: :cascade do |t|
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.boolean "internal_note", default: false, null: false
    t.bigint "sender_id"
    t.string "sender_type", limit: 32, default: "submitter", null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_package_id", null: false
    t.index ["internal_note"], name: "index_wine_package_messages_on_internal_note"
    t.index ["sender_id"], name: "index_wine_package_messages_on_sender_id"
    t.index ["wine_package_id"], name: "index_wine_package_messages_on_wine_package_id"
  end

  create_table "wine_package_quotes", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.bigint "created_by_id", null: false
    t.string "currency", limit: 8, default: "EUR", null: false
    t.jsonb "items", default: [], null: false
    t.string "service_type", limit: 32, default: "review", null: false
    t.string "status", limit: 32, default: "draft", null: false
    t.decimal "subtotal", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "tax", precision: 10, scale: 2, default: "0.0", null: false
    t.decimal "total", precision: 10, scale: 2, default: "0.0", null: false
    t.datetime "updated_at", null: false
    t.date "valid_until"
    t.bigint "wine_package_id", null: false
    t.index ["created_by_id"], name: "index_wine_package_quotes_on_created_by_id"
    t.index ["status"], name: "index_wine_package_quotes_on_status"
    t.index ["wine_package_id"], name: "index_wine_package_quotes_on_wine_package_id"
  end

  create_table "wine_packages", force: :cascade do |t|
    t.datetime "accepted_at"
    t.bigint "accepted_by_id"
    t.datetime "announced_at"
    t.datetime "arrived_at"
    t.boolean "auto_completed", default: false, null: false
    t.integer "billable_bottle_count"
    t.datetime "billable_confirmed_at"
    t.bigint "billable_confirmed_by_id"
    t.jsonb "contact_snapshot"
    t.datetime "created_at", null: false
    t.bigint "created_by_id"
    t.datetime "delivered_at"
    t.datetime "estimate_snapshot_at"
    t.integer "estimated_bottle_count"
    t.string "estimated_currency", limit: 8
    t.datetime "estimated_delivery_at"
    t.decimal "estimated_total", precision: 10, scale: 2
    t.decimal "estimated_unit_fee", precision: 10, scale: 2
    t.date "expected_at"
    t.string "guest_token_digest"
    t.datetime "guest_token_expires_at"
    t.datetime "guest_token_revoked_at"
    t.text "internal_notes"
    t.text "notes"
    t.bigint "producer_id"
    t.text "producer_notes"
    t.string "producer_reference", limit: 128
    t.datetime "rejected_at"
    t.bigint "rejected_by_id"
    t.text "rejection_reason"
    t.datetime "requested_at"
    t.bigint "requested_by_id"
    t.date "review_deadline"
    t.datetime "reviewed_at"
    t.bigint "reviewer_id"
    t.jsonb "shipping_address"
    t.text "shipping_notes"
    t.datetime "shipping_override_at"
    t.bigint "shipping_override_by_id"
    t.string "shipping_override_reason", limit: 255
    t.string "source", limit: 32, default: "manual", null: false
    t.string "status", limit: 32, default: "draft", null: false
    t.datetime "submitted_at"
    t.bigint "submitter_id"
    t.string "tracking_carrier", limit: 64
    t.string "tracking_number", limit: 128
    t.string "tracking_status", limit: 64
    t.datetime "tracking_status_updated_at"
    t.string "tracking_url", limit: 500
    t.datetime "updated_at", null: false
    t.index ["accepted_by_id"], name: "index_wine_packages_on_accepted_by_id"
    t.index ["created_by_id"], name: "index_wine_packages_on_created_by_id"
    t.index ["guest_token_digest"], name: "index_wine_packages_on_guest_token_digest"
    t.index ["producer_id"], name: "index_wine_packages_on_producer_id"
    t.index ["rejected_by_id"], name: "index_wine_packages_on_rejected_by_id"
    t.index ["requested_by_id"], name: "index_wine_packages_on_requested_by_id"
    t.index ["review_deadline"], name: "index_wine_packages_on_review_deadline"
    t.index ["reviewer_id"], name: "index_wine_packages_on_reviewer_id"
    t.index ["shipping_override_by_id"], name: "index_wine_packages_on_shipping_override_by_id"
    t.index ["status"], name: "index_wine_packages_on_status"
    t.index ["submitter_id"], name: "index_wine_packages_on_submitter_id"
    t.index ["tracking_number"], name: "index_wine_packages_on_tracking_number"
    t.check_constraint "status::text = ANY (ARRAY['draft'::character varying, 'requested'::character varying, 'accepted'::character varying, 'rejected'::character varying, 'announced'::character varying, 'in_transit'::character varying, 'arrived'::character varying, 'reviewing'::character varying, 'completed'::character varying, 'cancelled'::character varying, 'editorial_pending'::character varying, 'assessment_in_progress'::character varying, 'partially_approved'::character varying, 'approved'::character varying, 'quoted'::character varying, 'invoiced'::character varying, 'paid'::character varying, 'shipping_pending'::character varying, 'shipping_released'::character varying]::text[])", name: "wine_packages_status_check"
  end

  create_table "wine_packages_histories", force: :cascade do |t|
    t.bigint "accepted_by_id"
    t.datetime "announced_at"
    t.datetime "arrived_at"
    t.bigint "changed_by_id"
    t.jsonb "contact_snapshot"
    t.datetime "created_at", null: false
    t.bigint "created_by_id"
    t.datetime "delivered_at"
    t.datetime "estimated_delivery_at"
    t.datetime "expected_at"
    t.text "notes"
    t.string "operation", limit: 1, null: false
    t.bigint "producer_id"
    t.text "producer_notes"
    t.string "producer_reference"
    t.bigint "rejected_by_id"
    t.string "rejection_reason"
    t.datetime "requested_at"
    t.date "review_deadline"
    t.datetime "reviewed_at"
    t.bigint "reviewer_id"
    t.text "shipping_notes"
    t.datetime "shipping_override_at"
    t.bigint "shipping_override_by_id"
    t.string "source", limit: 32
    t.string "status", limit: 32, null: false
    t.datetime "submitted_at"
    t.bigint "submitter_id"
    t.string "tracking_carrier"
    t.string "tracking_number"
    t.string "tracking_status"
    t.datetime "tracking_status_updated_at"
    t.string "tracking_url"
    t.datetime "updated_at", null: false
    t.timestamptz "valid_from", default: -> { "now()" }, null: false
    t.timestamptz "valid_to"
    t.bigint "wine_package_id", null: false
    t.index ["changed_by_id"], name: "index_wine_packages_histories_on_changed_by_id"
    t.index ["valid_from", "valid_to"], name: "index_wine_packages_histories_on_valid_from_and_valid_to"
    t.index ["wine_package_id"], name: "index_wine_packages_histories_on_wine_package_id"
  end

  create_table "wine_profile_grapes", id: false, force: :cascade do |t|
    t.bigint "grape_id", null: false
    t.bigint "wine_profile_id", null: false
    t.index ["grape_id"], name: "index_wine_profile_grapes_on_grape_id"
    t.index ["wine_profile_id", "grape_id"], name: "index_wine_profile_grapes_on_wine_profile_id_and_grape_id", unique: true
  end

  create_table "wine_profile_regions", id: false, force: :cascade do |t|
    t.bigint "region_id", null: false
    t.bigint "wine_profile_id", null: false
    t.index ["region_id"], name: "index_wine_profile_regions_on_region_id"
    t.index ["wine_profile_id", "region_id"], name: "index_wine_profile_regions_on_wine_profile_id_and_region_id", unique: true
  end

  create_table "wine_profile_taste_parameters", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "score"
    t.bigint "taste_parameter_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_profile_id", null: false
    t.index ["taste_parameter_id", "wine_profile_id"], name: "idx_on_taste_parameter_id_wine_profile_id_d29b288454", unique: true
    t.index ["taste_parameter_id"], name: "index_wine_profile_taste_parameters_on_taste_parameter_id"
    t.index ["wine_profile_id", "taste_parameter_id"], name: "idx_on_wine_profile_id_taste_parameter_id_b0069b6cac", unique: true
    t.index ["wine_profile_id"], name: "index_wine_profile_taste_parameters_on_wine_profile_id"
  end

  create_table "wine_profiles", force: :cascade do |t|
    t.string "color"
    t.datetime "created_at", null: false
    t.text "grapes", default: [], array: true
    t.string "name"
    t.text "notes"
    t.text "parameters"
    t.text "regions", default: [], array: true
    t.text "serving"
    t.string "slug"
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_wine_profiles_on_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["slug"], name: "index_wine_profiles_on_slug", unique: true
  end

  create_table "wine_regions", force: :cascade do |t|
    t.bigint "region_id", null: false
    t.bigint "wine_id", null: false
    t.index ["region_id"], name: "index_wine_regions_on_region_id"
    t.index ["wine_id", "region_id"], name: "index_wine_regions_on_wine_id_and_region_id", unique: true
  end

  create_table "wine_taste_parameters", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "score"
    t.bigint "taste_parameter_id", null: false
    t.datetime "updated_at", null: false
    t.bigint "wine_id", null: false
    t.index ["taste_parameter_id", "wine_id"], name: "index_wine_taste_parameters_on_taste_parameter_id_and_wine_id", unique: true
    t.index ["taste_parameter_id"], name: "index_wine_taste_parameters_on_taste_parameter_id"
    t.index ["wine_id", "taste_parameter_id"], name: "index_wine_taste_parameters_on_wine_id_and_taste_parameter_id", unique: true
    t.index ["wine_id"], name: "index_wine_taste_parameters_on_wine_id"
  end

  create_table "wines", force: :cascade do |t|
    t.decimal "alcohol_percentage", precision: 10, scale: 2
    t.bigint "category_id"
    t.string "closure"
    t.string "color"
    t.datetime "created_at", null: false
    t.string "designation_name"
    t.boolean "fortified", default: false, null: false
    t.integer "likes_count", default: 0, null: false
    t.string "name"
    t.bigint "producer_id", null: false
    t.text "prompt"
    t.string "slug"
    t.boolean "sparkling", default: false, null: false
    t.datetime "updated_at", null: false
    t.integer "volume_ml"
    t.bigint "wine_profile_id"
    t.index ["category_id"], name: "index_wines_on_category_id"
    t.index ["name"], name: "index_wines_on_name_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["producer_id"], name: "index_wines_on_producer_id"
    t.index ["slug"], name: "index_wines_on_slug", unique: true
    t.index ["wine_profile_id"], name: "index_wines_on_wine_profile_id"
  end

  add_foreign_key "account_addresses", "accounts"
  add_foreign_key "account_addresses", "countries"
  add_foreign_key "account_invitations", "users"
  add_foreign_key "account_invitations", "users", column: "invited_by_id", on_delete: :nullify
  add_foreign_key "account_invitations", "users", column: "revoked_by_id", on_delete: :nullify
  add_foreign_key "accounts", "users"
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "addresses", "countries"
  add_foreign_key "addresses", "producers"
  add_foreign_key "article_categories", "articles"
  add_foreign_key "article_categories", "categories"
  add_foreign_key "article_producers", "articles"
  add_foreign_key "article_producers", "producers"
  add_foreign_key "article_project_notebooks", "article_project_vintages"
  add_foreign_key "article_project_producers", "article_projects"
  add_foreign_key "article_project_producers", "producers"
  add_foreign_key "article_project_reviews", "article_projects"
  add_foreign_key "article_project_reviews", "reviews"
  add_foreign_key "article_project_vintages", "article_projects"
  add_foreign_key "article_project_vintages", "vintages"
  add_foreign_key "article_projects", "articles", on_delete: :nullify
  add_foreign_key "article_projects", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "article_reviews", "articles"
  add_foreign_key "article_reviews", "reviews"
  add_foreign_key "article_tags", "articles"
  add_foreign_key "article_tags", "tags"
  add_foreign_key "article_vintages", "articles"
  add_foreign_key "article_vintages", "vintages"
  add_foreign_key "articles", "categories"
  add_foreign_key "articles", "users"
  add_foreign_key "billing_customers", "users"
  add_foreign_key "comments", "comments", column: "parent_id"
  add_foreign_key "comments", "users"
  add_foreign_key "follows", "users", on_delete: :cascade
  add_foreign_key "grape_regions", "grapes"
  add_foreign_key "grape_regions", "regions"
  add_foreign_key "grapes", "countries"
  add_foreign_key "likes", "users"
  add_foreign_key "log_objects", "logs"
  add_foreign_key "logs", "users"
  add_foreign_key "logs", "users", column: "impersonated_user_id"
  add_foreign_key "newsletter_consent_events", "newsletter_subscriptions"
  add_foreign_key "newsletter_consent_events", "users", column: "actor_id"
  add_foreign_key "newsletter_subscriptions", "users"
  add_foreign_key "notification_events", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "notification_preferences", "users", on_delete: :cascade
  add_foreign_key "notifications", "contact_messages"
  add_foreign_key "notifications", "notification_events", on_delete: :nullify
  add_foreign_key "notifications", "users", column: "actor_id", on_delete: :nullify
  add_foreign_key "notifications", "users", column: "recipient_id"
  add_foreign_key "notifications", "wine_packages"
  add_foreign_key "producer_grapes", "grapes"
  add_foreign_key "producer_grapes", "producers"
  add_foreign_key "producer_memberships", "producers"
  add_foreign_key "producer_memberships", "users"
  add_foreign_key "producer_memberships", "users", column: "created_by_id"
  add_foreign_key "producer_regions", "producers"
  add_foreign_key "producer_regions", "regions"
  add_foreign_key "producers", "countries", name: "fk_rails_producers_country", on_delete: :nullify
  add_foreign_key "producers", "countries", on_delete: :nullify
  add_foreign_key "push_subscriptions", "users", on_delete: :cascade
  add_foreign_key "regions", "countries"
  add_foreign_key "regions", "regions", column: "parent_id"
  add_foreign_key "review_categories", "categories"
  add_foreign_key "review_categories", "reviews"
  add_foreign_key "reviews", "categories"
  add_foreign_key "reviews", "users"
  add_foreign_key "reviews", "vintages"
  add_foreign_key "shipment_tracking_events", "wine_packages"
  add_foreign_key "shipment_trackings", "wine_packages"
  add_foreign_key "solid_queue_batch_executions", "solid_queue_batches", column: "batch_id", on_delete: :cascade
  add_foreign_key "solid_queue_batch_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_blocked_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_claimed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_failed_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_ready_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_recurring_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "solid_queue_scheduled_executions", "solid_queue_jobs", column: "job_id", on_delete: :cascade
  add_foreign_key "subscription_billing_prices", "subscriptions"
  add_foreign_key "subscription_changes", "user_subscriptions"
  add_foreign_key "subscription_changes", "users"
  add_foreign_key "subscription_subscription_features", "subscription_features"
  add_foreign_key "subscription_subscription_features", "subscriptions"
  add_foreign_key "trade_idempotency_keys", "wine_packages"
  add_foreign_key "user_identities", "users"
  add_foreign_key "user_roles", "roles"
  add_foreign_key "user_roles", "users"
  add_foreign_key "user_subscriptions", "subscriptions"
  add_foreign_key "user_subscriptions", "users"
  add_foreign_key "users", "subscriptions"
  add_foreign_key "vintages", "wines"
  add_foreign_key "wine_categories", "categories"
  add_foreign_key "wine_categories", "wines"
  add_foreign_key "wine_grapes", "grapes"
  add_foreign_key "wine_grapes", "wines"
  add_foreign_key "wine_package_attachments", "users", column: "uploaded_by_id"
  add_foreign_key "wine_package_attachments", "wine_package_items"
  add_foreign_key "wine_package_attachments", "wine_packages"
  add_foreign_key "wine_package_events", "users", column: "actor_id"
  add_foreign_key "wine_package_events", "wine_packages"
  add_foreign_key "wine_package_invoices", "users", column: "recorded_by_id"
  add_foreign_key "wine_package_invoices", "wine_package_quotes"
  add_foreign_key "wine_package_invoices", "wine_packages"
  add_foreign_key "wine_package_items", "reviews"
  add_foreign_key "wine_package_items", "vintages"
  add_foreign_key "wine_package_items", "wine_packages"
  add_foreign_key "wine_package_items", "wines", column: "catalogue_wine_id"
  add_foreign_key "wine_package_messages", "users", column: "sender_id"
  add_foreign_key "wine_package_messages", "wine_packages"
  add_foreign_key "wine_package_quotes", "users", column: "created_by_id"
  add_foreign_key "wine_package_quotes", "wine_packages"
  add_foreign_key "wine_packages", "producers"
  add_foreign_key "wine_packages", "users", column: "accepted_by_id"
  add_foreign_key "wine_packages", "users", column: "billable_confirmed_by_id"
  add_foreign_key "wine_packages", "users", column: "created_by_id"
  add_foreign_key "wine_packages", "users", column: "rejected_by_id"
  add_foreign_key "wine_packages", "users", column: "requested_by_id"
  add_foreign_key "wine_packages", "users", column: "reviewer_id"
  add_foreign_key "wine_packages", "users", column: "shipping_override_by_id"
  add_foreign_key "wine_packages", "users", column: "submitter_id"
  add_foreign_key "wine_profile_grapes", "grapes", name: "fk_rails_wpg_grape", on_delete: :cascade
  add_foreign_key "wine_profile_grapes", "grapes", on_delete: :cascade
  add_foreign_key "wine_profile_grapes", "wine_profiles", name: "fk_rails_wpg_wine_profile", on_delete: :cascade
  add_foreign_key "wine_profile_grapes", "wine_profiles", on_delete: :cascade
  add_foreign_key "wine_profile_regions", "regions", name: "fk_rails_wpr_region", on_delete: :cascade
  add_foreign_key "wine_profile_regions", "regions", on_delete: :cascade
  add_foreign_key "wine_profile_regions", "wine_profiles", name: "fk_rails_wpr_wine_profile", on_delete: :cascade
  add_foreign_key "wine_profile_regions", "wine_profiles", on_delete: :cascade
  add_foreign_key "wine_profile_taste_parameters", "taste_parameters"
  add_foreign_key "wine_profile_taste_parameters", "wine_profiles"
  add_foreign_key "wine_regions", "regions"
  add_foreign_key "wine_regions", "wines"
  add_foreign_key "wine_taste_parameters", "taste_parameters"
  add_foreign_key "wine_taste_parameters", "wines"
  add_foreign_key "wines", "categories"
  add_foreign_key "wines", "producers"
  add_foreign_key "wines", "wine_profiles", on_delete: :nullify
end
