module Api
  module V1
    class OffersController < BaseController
      # POST /api/v1/offers/:id/accept
      def accept
        # Policy scope: only offers on the user's own dealer's cars. Others get a 404.
        offer = Offer.joins(:car).where(cars: { dealer_id: current_user.dealer_id }).find(params[:id])

        # with_lock reloads the offer inside a transaction that holds a lock on it.
        # A second request for the same offer waits here until the first one commits,
        # then sees the offer is already accepted.
        order = offer.with_lock do
          next if offer.status == "accepted"

          offer.update!(status: "accepted")
          offer.car.update!(status: "sold")
          Order.create!(offer: offer, car: offer.car, amount: offer.amount)
        end

        if order
          render json: { order: { id: order.id, offer_id: order.offer_id, car_id: order.car_id, amount: order.amount.to_f } },
                 status: :created
        else
          render json: { error: "Offer already accepted" }, status: :conflict
        end
      rescue ActiveRecord::RecordNotUnique
        # The unique index on orders.offer_id is the backup: if two orders ever slip
        # past the lock, the database refuses the second one.
        render json: { error: "Offer already accepted" }, status: :conflict
      end
    end
  end
end
