require "rails_helper"

RSpec.describe "Dealer dashboard", type: :request do
  let(:dealer) { Dealer.create!(name: "Fast Cars") }
  let(:user) { create_user(dealer) }

  def add_car(price: 50_000, status: "available")
    Car.create!(dealer: dealer, make: "Toyota", model: "Camry", price: price, status: status)
  end

  it "shows the dealer's stats" do
    car = add_car(price: 40_000)
    add_car(price: 60_000, status: "sold")
    car.offers.create!(amount: 39_000)

    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: auth_headers(user)

    expect(response).to have_http_status(:ok)
    body = response.parsed_body
    expect(body["cars_total"]).to eq(2)
    expect(body["cars_by_status"]).to eq("available" => 1, "sold" => 1)
    expect(body["average_price"]).to eq(50_000.0)
    expect(body["pending_offers"]).to eq(1)
    expect(body["recent_cars"].find { |c| c["id"] == car.id }["offers_count"]).to eq(1)
  end

  it "logs in with the right password, and the token works on the next request" do
    post "/api/v1/login", params: { email: user.email, password: "secret123" }, as: :json
    expect(response).to have_http_status(:created)

    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: { "Authorization" => "Bearer #{response.parsed_body["token"]}" }
    expect(response).to have_http_status(:ok)
  end

  it "refuses to log in with the wrong password" do
    post "/api/v1/login", params: { email: user.email, password: "wrong" }, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(response.parsed_body).not_to have_key("token")
  end

  it "returns 401 when not logged in" do
    get "/api/v1/dealers/#{dealer.id}/dashboard"

    expect(response).to have_http_status(:unauthorized)
  end

  it "returns 401 for a made-up token" do
    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: { "Authorization" => "Bearer not-a-real-token" }

    expect(response).to have_http_status(:unauthorized)
  end

  it "returns 404 to another dealer's user" do
    other_user = create_user(Dealer.create!(name: "Other Dealer"))

    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: auth_headers(other_user)

    expect(response).to have_http_status(:not_found)
  end

  it "runs the same number of queries for 2 cars as for 10 (no N+1)" do
    headers = auth_headers(user)
    2.times { add_car.offers.create!(amount: 1_000) }
    few = count_queries { get "/api/v1/dealers/#{dealer.id}/dashboard", headers: headers }

    Rails.cache.clear
    8.times { add_car.offers.create!(amount: 1_000) }
    many = count_queries { get "/api/v1/dealers/#{dealer.id}/dashboard", headers: headers }

    expect(many).to eq(few)
  end

  it "has strict_loading on, so loading offers car by car raises" do
    add_car.offers.create!(amount: 1_000)

    car = Car.where(dealer_id: dealer.id).strict_loading.first

    expect { car.offers.to_a }.to raise_error(ActiveRecord::StrictLoadingViolationError)
  end

  it "serves the second request from the cache" do
    headers = auth_headers(user)
    add_car
    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: headers

    cached = count_queries { get "/api/v1/dealers/#{dealer.id}/dashboard", headers: headers }

    # Only the user and dealer lookups run. None of the stats queries do.
    expect(cached).to eq(2)
  end

  it "expires the cache when a car changes" do
    headers = auth_headers(user)
    car = add_car(price: 40_000)
    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: headers
    expect(response.parsed_body["average_price"]).to eq(40_000.0)

    car.update!(price: 45_000)

    get "/api/v1/dealers/#{dealer.id}/dashboard", headers: headers
    expect(response.parsed_body["average_price"]).to eq(45_000.0)
  end
end
