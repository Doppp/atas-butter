Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  root "dashboard#show"

  resources :production_weeks, path: "production", param: :delivery_date, only: %i[index show] do
    member do
      post :approve
      post :reopen
    end
  end
end
