Rails.application.routes.draw do
  get "up" => "rails/health#show", as: :rails_health_check

  namespace :api do
    namespace :v1 do
      post "login", to: "sessions#create"

      resources :dealers, only: [] do
        get :dashboard, on: :member
      end

      resources :offers, only: [] do
        post :accept, on: :member
      end
    end
  end
end
