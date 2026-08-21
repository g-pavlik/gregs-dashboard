Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  root "dashboard#index"
  get "/login", to: "sessions#new", as: :login
  get "/auth/github/callback", to: "sessions#create"
  get "/auth/gitlab/callback", to: "sessions#create"
  get "/auth/failure", to: "sessions#failure"
  delete "/logout", to: "sessions#destroy"
  resource :project_settings, only: :update
  patch "/projects/:id/visibility", to: "projects#update_visibility", as: :project_visibility

  namespace :work_items do
    resource :order, only: :update
  end

  resources :work_items, only: :update do
    member { post :soft_deprioritize }
    collection { post :soft_deprioritize }
  end
  resources :api_tokens, only: [ :create, :destroy ]
  resource :github_token, only: :update
  resource :gitlab_token, only: :update
  resources :unranked_items, only: :index
  resources :hook_events, only: :index
  get "/help", to: "help#show", as: :help
  post "/h/:token", to: "hooks#receive", as: :hook
  post "/webhooks/github/:project_id", to: "github_webhooks#receive", as: :github_webhook
end
