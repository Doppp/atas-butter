Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "dashboard#show"

  resources :orders, only: %i[index show new create] do
    collection { post :quote }
    member do
      get :contact
      post :mark_paid
      post :cancel
    end
  end
  resources :approvals, only: :index
  resources :proposals, only: [] do
    member do
      post :approve
      post :reject
    end
  end
  resources :agent_runs, only: %i[index show create] do
    collection { get :failures }
  end
  resources :messages, only: %i[index show] do
    collection do
      post :draft_reminders
      post :chase_payments
    end
  end
  resources :evals, only: %i[index create]
  resources :anomalies, only: :index do
    member { post :resolve }
  end
  resources :delivery_slots, only: %i[index create edit update]
  resources :imports, only: %i[index show create] do
    collection do
      post :sample
      post :reset_demo
      get "samples/:kind", action: :download_sample, as: :download_sample
    end
  end
  resources :production_weeks, path: "production", param: :delivery_date, only: %i[index show] do
    member do
      post :approve
      post :reopen
    end
  end
end
