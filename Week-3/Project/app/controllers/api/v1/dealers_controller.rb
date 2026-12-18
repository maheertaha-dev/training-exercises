module Api
  module V1
    class DealersController < BaseController
      # GET /api/v1/dealers/:id/dashboard
      def dashboard
        # Policy scope: only look inside the user's own dealer. Another dealer's id
        # isn't found, so the user gets a 404.
        dealer = Dealer.where(id: current_user.dealer_id).strict_loading.find(params[:id])

        # Cached. The key includes the dealer's updated_at, which changes whenever one
        # of its cars (or an offer on one) changes, so a change means a new key.
        stats = Rails.cache.fetch([ dealer, "dashboard_stats" ], expires_in: 1.hour) do
          build_stats(dealer)
        end

        render json: stats
      end

      private

      # A fixed number of queries, however many cars the dealer has.
      def build_stats(dealer)
        # strict_loading: loading a car's offers one car at a time raises an error
        # instead of quietly running a query per car (an N+1).
        cars = Car.where(dealer_id: dealer.id).strict_loading

        {
          dealer: { id: dealer.id, name: dealer.name },
          cars_total: cars.count,
          cars_by_status: cars.group(:status).count,
          average_price: cars.average(:price)&.round(2)&.to_f,
          pending_offers: Offer.where(car_id: cars.select(:id), status: "pending").count,
          # includes(:offers) loads every car's offers in one extra query.
          recent_cars: cars.includes(:offers).order(created_at: :desc, id: :desc).limit(5).map do |car|
            { id: car.id, make: car.make, model: car.model, price: car.price.to_f, status: car.status,
              offers_count: car.offers.size }
          end
        }
      end
    end
  end
end
