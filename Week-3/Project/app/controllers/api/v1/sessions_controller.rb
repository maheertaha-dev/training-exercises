module Api
  module V1
    class SessionsController < BaseController
      skip_before_action :authenticate!

      # POST /api/v1/login
      def create
        user = User.find_by(email: params[:email].to_s.downcase)

        # authenticate hashes the password given and compares it with password_digest.
        if user&.authenticate(params[:password].to_s)
          render json: { token: user.generate_token_for(:auth) }, status: :created
        else
          render json: { error: "Invalid email or password" }, status: :unauthorized
        end
      end
    end
  end
end
