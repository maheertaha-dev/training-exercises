# Week 2 test answers

**1. Walk through what happens between Puma receiving `GET /api/v1/cars/42` and the JSON leaving.**

1. Puma (the web server) receives the request and passes it to Rails.
2. The request goes through Rails middleware, small steps that handle things like logging and reading parameters.
3. The router looks at `config/routes.rb` and finds that this URL goes to `CarsController#show` with `params[:id] = "42"`.
4. Rails runs any `before_action` methods, then the `show` action.
5. `Car.find(42)` asks the database for the car. If it doesn't exist, we send back a 404.
6. `render json:` turns the car into JSON and sets the status to 200.
7. The response goes back through the middleware, and Puma sends it to the client.

**2. Write the routes for cars with nested inspections under `/api/v1`, index, show and create only.**

```ruby
namespace :api do
  namespace :v1 do
    resources :cars, only: [:index, :show, :create] do
      resources :inspections, only: [:index, :show, :create]
    end
  end
end
```

**3. Write the strong parameters for a car with make, model, price and an array of feature ids.**

```ruby
def car_params
  params.require(:car).permit(:make, :model, :price, feature_ids: [])
end
```

`feature_ids: []` means "allow a list of values". It has to come last.

**4. What does `rescue_from ActiveRecord::RecordNotFound, with: :not_found` do, and what should `not_found` render?**

When `find` can't find a record, Rails raises an error. Normally that becomes a 500 error. `rescue_from` catches the error and calls our `not_found` method instead.

`not_found` should send status 404 with a short JSON message:

```ruby
def not_found
  render json: { error: "Not found" }, status: :not_found
end
```

**5. Write a migration that adds a non-null price to cars and an index on `dealer_id`.**

```ruby
class AddPriceToCars < ActiveRecord::Migration[8.1]
  def change
    add_column :cars, :price, :decimal, precision: 12, scale: 2, null: false, default: 0
    add_index :cars, :dealer_id
  end
end
```

The default is needed if the table already has cars. Without it, the old rows would have no price, which `null: false` doesn't allow.

**6. Why pair a uniqueness validation with a unique index?**

The validation checks the database for a duplicate first, then saves. If two requests come in at the same time, both checks can pass and both save, so you get a duplicate.

The unique index is a rule in the database itself, so the second save fails. The validation is still useful because it gives the user a nice error message.

**7. Write a scope for cars under a price that are available, and use it from a controller.**

```ruby
class Car < ApplicationRecord
  scope :available_under, ->(price) { where(status: "available").where("price < ?", price) }
end
```

```ruby
class CarsController < ApplicationController
  def index
    cars = Car.available_under(params[:max_price])
    render json: cars
  end
end
```

**8. Explain `joins` versus `includes` with an example of when each is right.**

- `joins` is for **filtering** by another table. It doesn't load the other records.

  ```ruby
  # Cars that have a failed inspection
  Car.joins(:inspections).where(inspections: { status: "failed" })
  ```

- `includes` is for **loading** the other records ahead of time, so you don't run one extra query per record (the N+1 problem).

  ```ruby
  # Loads all the dealers in one query instead of one query per car
  Car.includes(:dealer).each { |car| puts car.dealer.name }
  ```

**9. Which keys should a paginated JSON response include for an infinite-scroll list?**

```json
{
  "data": [ ... ],
  "meta": { "page": 1, "per_page": 20, "total": 95, "next_page": 2 }
}
```

The most important one is `next_page`. The app loads it when the user reaches the bottom, and when it's `null` there's nothing more to load.

**10. Write a request spec that posts an invalid car and expects a 422 with an errors key.**

```ruby
require "rails_helper"

RSpec.describe "Cars API", type: :request do
  it "returns 422 when the car is invalid" do
    post "/api/v1/cars", params: { car: { make: "", price: -1 } }, as: :json

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body).to have_key("errors")
  end
end
```
