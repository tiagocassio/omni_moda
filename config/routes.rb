Rails.application.routes.draw do
  mount Lookbook::Engine, at: "/lookbook" if Rails.env.development?

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  get "up" => "rails/health#show", as: :rails_health_check

  resource :session, only: %i[new create destroy]
  get "login", to: "sessions#new", as: :login
  delete "logout", to: "sessions#destroy", as: :logout

  get "dashboard", to: "dashboard#show", as: :dashboard

  namespace :admin do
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
  end

  namespace :webhooks do
    get "instagram", to: "instagram#verify"
    post "instagram", to: "instagram#create"

    post "whatsapp/wuzapi/:store_slug", to: "whatsapp#wuzapi"

    get "whatsapp/meta", to: "whatsapp#meta_verify_root"
    get "whatsapp/meta/:store_slug", to: "whatsapp#meta_verify"
    post "whatsapp/meta/:store_slug", to: "whatsapp#meta_create"
  end

  # Public link-in-bio storefront, accessible on the root domain.
  get "s/:store_slug", to: "storefronts#show", as: :storefront

  root "home#show"
end
