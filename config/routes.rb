Rails.application.routes.draw do
  # Rails' default health check (Rails::HealthController). `render.yaml`
  # points Render's healthCheckPath here, so a deploy is only reported live
  # once Puma is actually serving requests — Thruster binds its port (:80)
  # before Puma finishes booting, which otherwise produces boot-window 502s.
  get "up" => "rails/health#show", as: :rails_health_check

  devise_for :users,
    path: "api/v1/auth",
    path_names: {
      sign_in: "sign_in",
      sign_out: "sign_out",
      registration: "sign_up"
    },
    controllers: {
      sessions: "api/v1/sessions",
      registrations: "api/v1/registrations",
      passwords: "api/v1/passwords"
    },
    defaults: { format: :json }

  # Email verification (token from the link in the verification email).
  get "api/v1/email-verifications/:token", to: "api/v1/email_verifications#show"
  post "api/v1/email-verifications/resend", to: "api/v1/email_verifications_resend#create"

  root "web/dashboard#index"

  get "login", to: "web/sessions#new"
  post "login", to: "web/sessions#create"
  delete "logout", to: "web/sessions#destroy"
  get "signup", to: "web/registrations#new"
  post "signup", to: "web/registrations#create"

  # SPA-style public pages matching the React app's routes.
  get "quiz", to: "web/quiz#index"
  get "quiz/search", to: "web/quiz#search", defaults: { format: :json }
  get "finder", to: "web/finder#index"
  get "finder/matches", to: "web/finder#matches", as: :finder_matches
  get "search", to: "web/search#index"
  get "search/results", to: "web/search#results", as: :search_results, defaults: { format: :json }
  get "about", to: "web/about#index"
  get "subscribe", to: "web/subscribe#index"
  post "subscribe", to: "web/subscribe#create"
  get "account", to: "web/accounts#show", as: :account
  patch "account", to: "web/accounts#update"
  patch "account/password", to: "web/accounts#update_password"

  get "wines/:wine_id/vintages/:vintage_id/reviews", to: "wines#vintage_reviews",
      defaults: { format: :json }
  resources :wines do
    collection do
      get :search
    end
    member do
      patch :purge_image
    end
  end
  resources :producers do
    member do
      post :link_wine
    end
  end
  resources :vintages
  resources :taste_parameters
  resources :wine_profiles
  resources :reviews do
    member do
      patch :purge_image
    end
  end
  resources :articles do
    member do
      patch :purge_image
      patch :add_review
      patch :remove_review
      patch :toggle_review_status
    end
  end
  resources :categories do
    collection { patch :reorder }
    member { post :link_wine }
  end
  resources :tags
  resources :countries do
    member { post :link_producer }
  end
  resources :regions do
    member do
      post :link_wine
      post :link_producer
    end
  end
  resources :grapes do
    collection { get :search }
    member do
      post :link_wine
      post :link_producer
      post :producers
    end
  end
  resources :wine_taste_parameters
  resources :test_parameters

  get "user_roles", to: "user_roles#index"
  patch "user_roles/:user_id", to: "user_roles#update", as: :user_role
  post "user_roles/impersonate/:user_id", to: "user_roles#start_impersonation", as: :start_impersonation
  delete "user_roles/impersonate", to: "user_roles#stop_impersonation", as: :stop_impersonation

  namespace :api do
    namespace :v1 do
      get "health", to: "health#index"
      get "health/detailed", to: "health#detailed"
      get "health/search_index", to: "health#search_index"
      get "health/processes", to: "health#processes"

      # --- Diagnostics: health e-mail tool (issue #167) ------------------------- #
      # `email_transport` is public (no auth) so the React ApiHealth page can
      # render the email-status row without a token. `send_test_email` is
      # admin-only (authenticate_admin!).
      get  "health/email/transport",    to: "health#email_transport",    as: :health_email_transport
      post "health/email/test",         to: "health#send_test_email",    as: :health_send_test_email

      # --- Diagnostics: notification tool ------------------------------------- #
      # Delivers a real in-app notification to the signed-in admin so the
      # notification bell (GET /api/v1/notifications/unread_count) can be
      # verified end to end. Admin-only like the e-mail test.
      post "health/notifications/test", to: "health#send_test_notification", as: :health_send_test_notification


      # Private test-access gate (see TestAccessToken): password -> signed
      # token; token verification for the SPA on boot.
      post "test_access", to: "test_access#create"
      get "test_access", to: "test_access#show"
      get "logs", to: "logs#index"
      get "logs/audit", to: "logs#audit_logs"
      get "logs/:id", to: "logs#show"
      post "images", to: "images#create"
      delete "images/:id", to: "images#destroy"
      patch "images/reorder", to: "images#reorder"
      patch "images/:id/primary", to: "images#set_primary"
      resources :producers do
        collection do
          get :search
        end
        member do
          post :logo, action: :attach_logo
          delete :logo, action: :remove_logo
          post :link_wine
          post :link_producer
          get :memberships, to: "producer_memberships#index_for_producer"
        end
      end
      resources :wines do
        collection do
          get :search
          get :grouped
          get :advanced_search
        end
        resource :like, only: [ :create, :destroy ], controller: "wine_likes"
        resources :comments, only: [ :index, :create ], controller: "wine_comments"
        resources :vintages, only: [ :create ] do
          resources :reviews, only: [ :index, :create ]
        end
      end
      resources :reviews, only: [ :index, :show, :update, :destroy ] do
        collection do
          get :my_reviews
          get :grouped
        end
        member do
          # "More reviews" footer on the review page: newest reviews sharing this
          # one's categories.
          get :related
        end
        resource :like, only: [ :create, :destroy ], controller: "review_likes"
        resources :comments, only: [ :index, :create ], controller: "review_comments"
      end
      resources :sources, only: [ :index ]
      resources :articles, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          get :my_articles
          get :grouped
        end
        member do
          # "More articles" footer on the article page: newest articles sharing
          # this one's categories.
          get :related
        end
        resource :like, only: [ :create, :destroy ], controller: "article_likes"
        resources :comments, only: [ :index, :create ], controller: "article_comments"
      end
      resources :article_projects, only: [ :index, :show, :create, :update, :destroy ] do
        collection { get :lookup }
        resources :article_project_vintages, only: [] do
          resources :notebooks,
                    controller: "article_project_notebooks",
                    param: :notebook_id,
                    only: [ :index, :create, :show, :update, :destroy ] do
            member { post :review, action: :create_review }
          end
        end
      end
      # Comments that are not nested under a commentable: replying to a comment,
      # and editing / soft-deleting one. A reply inherits its commentable from the
      # parent comment, so the client never supplies a commentable_type/id.
      resources :comments, only: [ :update, :destroy ] do
        resources :replies, only: [ :create ], controller: "comments", action: :create_reply
      end
      resources :categories, only: [ :index, :show, :create, :update, :destroy ] do
        collection do
          get :counts
          patch :reorder
        end
        member do
          post :link_wine
          post :link_producer
          post :link_review
          post :link_article
        end
      end
      resources :wine_profiles do
        collection do
          get :search
        end
      end
            resources :taste_parameters
      resources :grapes do
        collection { get :search }
        member do
          post :link_wine
          post :link_producer
        end
      end
      resources :countries do
        member { post :link_producer }
      end
      resources :regions do
        collection do
          get :tree
        end
        member do
          post :link_wine
          post :link_producer
        end
      end

      # --- Wine packages: the reviewing workflow ---------------------------
      # CRUD plus explicit workflow actions — never a free-form status write.
      # Issue #199 adds the producer-facing lifecycle (submit/withdraw), the
      # read-only timeline/progress projections and typed attachments.
      resources :wine_packages do
        member do
          post :mark_arrived
          post :mark_in_transit
          post :start_reviewing
          post :mark_completed
          post :reopen
          post :cancel
          post :accept
          post :reject
          # Producer request lifecycle (issue #199).
          post :submit
          post :withdraw
          post :restore_draft
          # Read-only projections for the producer dashboard.
          get :timeline
          get :progress
        end

        # The wine lines of a package (nested CRUD; create_review starts the
        # ordinary review flow from a line).
        resources :items,
                  controller: "wine_package_items",
                  only: [ :create, :update, :destroy ] do
          member { post :create_review }
        end

        # Typed attachments per package (and per item, via :wine_package_item_id).
        resources :attachments,
                  controller: "wine_package_attachments",
                  only: [ :index, :create, :destroy ]

        # Tracking is a singleton per package: read it, upsert it, refresh it
        # from the resolved carrier provider.
        resource :shipment_tracking,
                 controller: "shipment_trackings",
                 only: [ :show, :update ] do
          post :refresh
        end

        # Billing (IDENTITY_214): manual review-fee invoicing.
        resource :billing, controller: "wine_package_billing", only: [ :show, :update ]
        resources :invoices, controller: "wine_package_invoices", only: [ :create ] do
          member do
            post :mark_paid
            post :cancel
            post :send_email
            post :generate_pdf
            get  :pdf
          end
        end
      end

      # Staff-wide invoice overview (IDENTITY_214): Admins/Editors only —
      # read-only cross-package listing; mutations stay on the nested routes.
      resources :invoices, only: [ :index ]

      # --- Public contact form (IDENTITY_209) ------------------------------- #
      # Anonymous by design: visitors write to the team without an account.
      # Turnstile + Rack::Attack + a honeypot protect the intake; the inbox is
      # a separate, role-guarded/Admin namespace (never mixed with this path).
      namespace :admin do
        resources :contact_messages, only: [ :index, :show, :update ],
                  controller: "contact_messages"
      end
      resources :contact_messages, only: [ :create ]

      # --- Trade portal (IDENTITY_206) --------------------------------------
      # Public submission + guest access are UNAUTHENTICATED by design (§1.2);
      # abuse protection is the platform concern (Turnstile / Rack::Attack).
      # Everything under /trade requires a JWT, EXCEPT the guest_* paths which
      # authenticate with the single-package guest token.
      namespace :trade do
        post "submissions", to: "submissions#create"
        get "submissions/check_email", to: "submissions#check_email"
        get "pricing", to: "pricing#show"

        get "my-packages", to: "packages#index"
        get "packages/:id", to: "packages#show", as: :package
        # "Submitted as a guest, then logged in": link the unclaimed submission
        # to the signed-in account when the contact email matches.
        post "packages/:id/claim", to: "packages#claim_by_email", as: :package_claim
        patch "packages/:id/shipping_address", to: "packages#update_shipping_address",
              as: :package_shipping_address

        get "guest_packages/:token", to: "packages#guest_show", as: :guest_package
        post "guest_packages/:token/claim", to: "packages#claim", as: :guest_package_claim

        get "packages/:package_id/messages", to: "messages#index", as: :package_messages
        post "packages/:package_id/messages", to: "messages#create", as: :package_message_create

        post "invoices/:invoice_id/checkout", to: "payments#create", as: :invoice_checkout
      end

      # Trade Management (Editor/Admin only, enforced in the controller).
      namespace :admin do
        namespace :trade do
          resources :packages, only: [ :index, :show ], controller: "packages" do
            member do
              patch :assess
              post :match_producer
              post :internal_note
              post :release_shipping
            end
            # Item-level editorial/receipt actions live in the same packages
            # controller (controller: "packages") so the shared set_package
            # authorisation applies.
            resources :items, only: [], param: :item_id, controller: "packages" do
              member do
                patch :receipt
                post :match_catalogue
                post :assign_reviewer
              end
            end
            resources :quotes, only: [ :create ], controller: "quotes" do
              member do
                # `send` is a Ruby Kernel method — routing `post :send` would
                # dispatch Controller#send and blow up. Point the member route
                # at the real action name.
                post :send, action: :send_quote
                post :accept
              end
            end
            # Conversation with the submitter: staff read the shared thread and
            # reply; each reply notifies the submitter.
            resources :messages, only: [ :index, :create ], controller: "messages"
          end
        end
      end


      # The signed-in user's own notifications (deadline reminders).
      resources :notifications, only: [ :index ] do
        collection do
          patch :mark_all_read
          get :unread_count
        end
        member { patch :mark_read }
      end
      resources :push_subscriptions, only: [ :index, :create, :destroy ] do
        collection { get :vapid_public_key }
      end

      # --- Follows (issue #192) -------------------------------------------- #
      # The signed-in user's subscriptions to Producers / Wines / Reviews /
      # Articles. `status` answers "am I following this target?" for detail
      # pages; `statuses` batch-answers it for list pages.
      resources :follows, only: [ :index, :create, :destroy ] do
        collection do
          get :status
          get :statuses
        end
      end

      # Billing — checkout session and customer portal (authenticated).
      post "billing/checkout", to: "billing#checkout"
      post "billing/portal", to: "billing#portal"
      # Reconcile a Checkout Session after Stripe redirects back (no webhook needed).
      post "billing/confirm", to: "billing#confirm"
      # Unified plan change (upgrade pays the prorated difference; downgrade is
      # scheduled effective at the next renewal).
      post "billing/change/preview", to: "billing#change_preview"
      post "billing/change/confirm", to: "billing#change_confirm"

      # Stripe webhook (no authentication — verified via webhook signature).
      post "webhooks/stripe", to: "webhooks#stripe"

      # --- Social authentication -------------------------------------------
      # Provider sign-in. The credential (provider ID/access token) is posted
      # here and verified server-side; the endpoint signs the resolved User in
      # with the ordinary Devise scope, so the JWT and response payload are
      # identical to email/password sign-in (see SocialAuthController).
      %w[google apple microsoft facebook].each do |provider|
        post "auth/#{provider}",
             to: "social_auth#create",
             defaults: { provider: provider }
      end

      # Connected sign-in methods for the authenticated User. Linking adds an
      # authentication identity only — never a User, Account or subscription.
      get "auth/identities", to: "user_identities#index"
      post "auth/identities/:provider", to: "user_identities#create"
      delete "auth/identities/:id", to: "user_identities#destroy"

      get "me", to: "users#me"

get "invoices/report", to: "api/v1/invoices#report", as: :invoices_report, defaults: { format: "pdf" }
      get "stats", to: "stats#index"

      # Content analytics beacon (public; anonymous allowed)
      namespace :analytics do
        post "views", to: "views#create"
        post "events", to: "views#create"

        # Reporting endpoints (authenticated; Reviewer/Editor/Admin only)
        get "summary", to: "reports#summary"
        get "top_content", to: "reports#top_content"
        get "content/:content_type/:id", to: "reports#content_detail"
        get "timeseries", to: "reports#timeseries"
        get "wine-insights", to: "reports#wine_insights"

        # Diagnostics endpoints (Admin only; explicit debug permission required)
        get "diagnostics/accepted", to: "diagnostics#accepted"
        get "diagnostics/exclusion_reasons", to: "diagnostics#exclusion_reasons"
      end

      resources :users, only: [ :create ] do
        collection { get :search }
        member do
          patch :assign_roles
          patch :assign_subscription
          patch :account, action: :update_account
          patch :invitation_email
          get :show
          delete :soft_delete
          delete :hard_delete
          post :reactivate
        end
        get :producer_memberships, to: "producer_memberships#index"
        post :producer_memberships, to: "producer_memberships#create"
        patch "producer_memberships/:id", to: "producer_memberships#update"
        delete "producer_memberships/:id", to: "producer_memberships#destroy"
        resources :invitations, controller: "account_invitations", only: [ :index, :create ] do
          collection do
            post :resend
            post :revoke
          end
        end
      end
      get "roles", to: "users#roles"

      post "invitations/validate", to: "invitations#validate"
      post "invitations/accept", to: "invitations#accept"

      # User impersonation (admin only): start, stop, and status check.
      # A single resource gives us create (POST /impersonations),
      # destroy (DELETE /impersonations), and a custom status endpoint.
      resource :impersonation, controller: "impersonations", only: [ :create, :destroy, :show ] do
        get :status, on: :collection, action: :show
      end

      # Global configuration (admin only): singleton settings for the
      # Configuration page — audit-log persistence toggle plus the email-test
      # settings. Custom (user-added) settings are managed through the nested
      # settings resource.
      resource :configuration, controller: "configurations", only: [ :show, :update ] do
        resources :settings, only: [ :index, :create, :update, :destroy ], module: "configuration"
      end

      get "account", to: "accounts#show"
      patch "account", to: "accounts#update"
      patch "account/password", to: "accounts#update_password"
      patch "account/analytics_opt_out", to: "accounts#update_analytics_opt_out"
      get "account/producers", to: "accounts#my_producers"
      get "account/notification_preferences", to: "accounts#show_notification_preferences"
      patch "account/notification_preferences", to: "accounts#update_notification_preferences"

      # --- Newsletter (public + authenticated) ----------------------------------- #
      # Public endpoints - generic responses to prevent enumeration
      post "newsletter/subscriptions", to: "newsletter_subscriptions#create"
      get "newsletter/confirm", to: "newsletter_confirmations#show"
      post "newsletter/unsubscribe", to: "newsletter_unsubscribes#create"

      # Authenticated endpoints - full status for current user
      get "account/newsletter_subscription", to: "account_newsletter_subscriptions#show"
      post "account/newsletter_subscription", to: "account_newsletter_subscriptions#create"

      # Provider webhook endpoint
      post "newsletter/provider_webhooks/:provider", to: "newsletter_provider_webhooks#create"

      # Admin newsletter endpoints
      namespace :admin do
        get "newsletter/dashboard", to: "newsletter#dashboard"
        get "newsletter/subscriptions", to: "newsletter#index"
        get "newsletter/subscriptions/:id", to: "newsletter#show"
        post "newsletter/sync", to: "newsletter#sync"
        get "newsletter/sync_logs", to: "newsletter#sync_logs"
      end

      resources :subscriptions, only: [ :index, :show, :create, :update, :destroy ]
    end
  end
end
