module Api
  module V1
    # Every API controller inherits from this. It checks the login token on each request.
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      before_action :authenticate!

      # A record that doesn't exist, or that this user isn't allowed to see, is a 404.
      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "Not found" }, status: :not_found
      end

      private

      attr_reader :current_user

      # Reads "Authorization: Bearer <token>" and finds the user it was made for.
      def authenticate!
        @current_user = authenticate_with_http_token do |token|
          User.find_by_token_for(:auth, token)
        end

        render json: { error: "Unauthorized" }, status: :unauthorized unless @current_user
      end
    end
  end
end
