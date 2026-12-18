require "rails_helper"

RSpec.describe "Accepting an offer", type: :request do
  let(:dealer) { Dealer.create!(name: "Fast Cars") }
  let(:user) { create_user(dealer) }
  let(:car) { Car.create!(dealer: dealer, make: "Toyota", model: "Camry", price: 50_000) }
  let(:offer) { car.offers.create!(amount: 48_000) }

  it "creates an order and marks the offer accepted and the car sold" do
    post "/api/v1/offers/#{offer.id}/accept", headers: auth_headers(user)

    expect(response).to have_http_status(:created)
    expect(offer.reload.status).to eq("accepted")
    expect(car.reload.status).to eq("sold")
    expect(Order.where(offer: offer).count).to eq(1)
  end

  it "returns 409 when the offer was already accepted" do
    post "/api/v1/offers/#{offer.id}/accept", headers: auth_headers(user)
    post "/api/v1/offers/#{offer.id}/accept", headers: auth_headers(user)

    expect(response).to have_http_status(:conflict)
    expect(Order.count).to eq(1)
  end

  it "returns 404 to another dealer's user" do
    other_user = create_user(Dealer.create!(name: "Other Dealer"))

    post "/api/v1/offers/#{offer.id}/accept", headers: auth_headers(other_user)

    expect(response).to have_http_status(:not_found)
    expect(Order.count).to eq(0)
  end

  it "returns 401 when not logged in" do
    post "/api/v1/offers/#{offer.id}/accept"

    expect(response).to have_http_status(:unauthorized)
  end

  it "has a unique index, so the database refuses a second order for one offer" do
    Order.create!(offer: offer, car: car, amount: offer.amount)

    expect { Order.create!(offer: offer, car: car, amount: offer.amount) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  describe "two requests at the same time" do
    # The two requests run on their own threads with their own database connections,
    # so they can't share the test's transaction. Save for real and clean up after.
    self.use_transactional_tests = false

    after { [ Order, Offer, Car, User, Dealer ].each(&:delete_all) }

    it "creates only one order" do
      path = "/api/v1/offers/#{offer.id}/accept"
      headers = auth_headers(user)
      ready = Queue.new
      go = Queue.new

      threads = 2.times.map do
        Thread.new do
          session = ActionDispatch::Integration::Session.new(Rails.application)
          ready << true
          go.pop # wait here so both requests start together
          session.post(path, headers: headers)
          session.response.status
        end
      end
      2.times { ready.pop }
      2.times { go << true }

      statuses = threads.map(&:value)

      expect(statuses).to contain_exactly(201, 409)
      expect(Order.where(offer_id: offer.id).count).to eq(1)
    end
  end
end
