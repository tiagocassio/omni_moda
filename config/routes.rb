Rails.application.routes.draw do
  mount Lookbook::Engine, at: "/lookbook" if Rails.env.development?

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check
  get "up/ops", to: "ops/health#show", as: :ops_health

  resource :session, only: %i[new create destroy]
  get "login", to: "sessions#new", as: :login
  delete "logout", to: "sessions#destroy", as: :logout

  get "dashboard", to: "dashboard#show", as: :dashboard

  namespace :admin do
    resource :settings, only: %i[show update]

    resources :reservations, only: %i[index]
    resources :orders, only: %i[index show] do
      member do
        patch :confirm_payment
        patch :cancel
      end
    end

    resources :products do
      resources :variants, only: [] do
        member do
          patch :adjust_stock
        end
      end
    end

    resources :social_posts, only: %i[index create] do
      member do
        patch :pin_highlight
        post :retry_publish
      end
    end

    resources :conversations, only: %i[index show] do
      member do
        post :reply
        patch :toggle_handoff
      end
    end

    resources :agent_runs, only: %i[index show]

    resources :try_on_jobs, only: %i[index show] do
      member do
        patch :revoke
        patch :purge
      end
    end
  end

  namespace :webhooks do
    post "payments/pix/:store_slug", to: "payments/pix#create", as: :pix_payment

    get "instagram", to: "instagram#verify"
    post "instagram", to: "instagram#create"

    post "whatsapp/wuzapi/:store_slug", to: "whatsapp#wuzapi"

    get "whatsapp/meta", to: "whatsapp#meta_verify_root"
    get "whatsapp/meta/:store_slug", to: "whatsapp#meta_verify"
    post "whatsapp/meta/:store_slug", to: "whatsapp#meta_create"
  end

  # Public link-in-bio storefront, accessible on the root domain.
  get "s/:store_slug", to: "storefronts#show", as: :storefront
  post "s/:store_slug/reservations", to: "storefronts#reserve", as: :storefront_reservations
  post "s/:store_slug/reserve", to: "storefronts#reserve", as: :storefront_reserve
  post "s/:store_slug/checkout", to: "storefronts#checkout", as: :storefront_checkout
  get "s/:store_slug/orders/:code", to: "storefronts#order", as: :storefront_order
  post "s/:store_slug/try_on/consents", to: "storefronts/try_on#consent", as: :storefront_try_on_consents
  post "s/:store_slug/try_on/consent", to: "storefronts/try_on#consent", as: :storefront_try_on_consent
  post "s/:store_slug/try_on/consents/revoke", to: "storefronts/try_on#revoke_consent",
       as: :storefront_try_on_consent_revoke
  post "s/:store_slug/try_on", to: "storefronts/try_on#create", as: :storefront_try_ons
  get "s/:store_slug/try_on/:id", to: "storefronts/try_on#show", as: :storefront_try_on
  post "s/:store_slug/try_on/:id/revoke", to: "storefronts/try_on#revoke", as: :revoke_storefront_try_on
  delete "s/:store_slug/try_on/:id", to: "storefronts/try_on#revoke", as: :storefront_try_on_destroy

  root "home#show"
end
