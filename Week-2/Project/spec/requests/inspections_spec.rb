require "rails_helper"

RSpec.describe "Inspections API", type: :request do
  let(:car) { Car.create!(make: "Toyota", model: "Corolla", price: 52_500) }

  it "lists a car's inspections with page info" do
    12.times { car.inspections.create!(inspector_name: "Ali", status: "passed", mileage: 1000) }

    get "/api/v1/cars/#{car.id}/inspections"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body["inspections"].length).to eq(10)
    expect(response.parsed_body["meta"]).to eq("page" => 1, "per_page" => 10, "total" => 12, "next_page" => 2)
  end

  it "shows one inspection" do
    inspection = car.inspections.create!(inspector_name: "Ali", status: "passed", mileage: 1000)

    get "/api/v1/cars/#{car.id}/inspections/#{inspection.id}"

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body["inspector_name"]).to eq("Ali")
  end

  it "creates an inspection" do
    params = { inspection: { inspector_name: "Ali", status: "passed", mileage: 1000 } }

    post "/api/v1/cars/#{car.id}/inspections", params: params, as: :json

    expect(response).to have_http_status(:created)
    expect(car.inspections.count).to eq(1)
  end

  it "returns 422 with errors when the input is invalid" do
    params = { inspection: { inspector_name: "", status: "good", mileage: -5 } }

    post "/api/v1/cars/#{car.id}/inspections", params: params, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["errors"].keys).to contain_exactly("inspector_name", "status", "mileage")
  end

  it "returns 404 when the car does not exist" do
    get "/api/v1/cars/999/inspections"

    expect(response).to have_http_status(:not_found)
  end
end
