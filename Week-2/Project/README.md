# Week 2 — Practical: Inspections API

A small Rails API. A car has many inspections. You can list, view and create a car's
inspections.

The answers to the Week 2 test are in [test-answers.md](test-answers.md).

## Endpoints

| Method | URL | What it does |
|---|---|---|
| GET | `/api/v1/cars/:car_id/inspections?page=1` | Lists a car's inspections, 10 per page |
| GET | `/api/v1/cars/:car_id/inspections/:id` | Shows one inspection |
| POST | `/api/v1/cars/:car_id/inspections` | Creates an inspection |

## How to run it

```bash
bundle install
bundle exec rake db:migrate
bundle exec ruby -e 'require "./config/application"; Car.create!(make: "Toyota", model: "Corolla", price: 52500)'
bundle exec puma -p 3000
```

The third line adds one car, so there's something to add inspections to.

## How to test it

```bash
bundle exec rspec
```

## Sample requests

```bash
curl localhost:3000/api/v1/cars/1/inspections
```

```json
{
  "inspections": [ { "id": 1, "car_id": 1, "inspector_name": "Ali", "status": "passed", "mileage": 1000, "notes": null, "created_at": "..." } ],
  "meta": { "page": 1, "per_page": 10, "total": 1, "next_page": null }
}
```

Bad input gets a 422 and the errors for each field:

```bash
curl -X POST localhost:3000/api/v1/cars/1/inspections \
  -H 'Content-Type: application/json' \
  -d '{"inspection":{"inspector_name":"","status":"good","mileage":-5}}'
```

```json
{ "errors": { "inspector_name": ["can't be blank"], "status": ["is not included in the list"], "mileage": ["must be greater than or equal to 0"] } }
```

A car that doesn't exist gets a 404:

```json
{ "error": "Not found" }
```

## Files

| File | What it does |
|---|---|
| `Gemfile` / `Gemfile.lock` | The gems: rails, sqlite3, puma, rspec-rails. |
| `config/application.rb` | Sets up and starts the Rails app. |
| `config/database.yml` | Where the SQLite database files go. |
| `config/routes.rb` | The inspection routes, nested under cars. |
| `config.ru` | Lets `puma` start the app. |
| `Rakefile` | Lets `rake db:migrate` work. |
| `db/migrate/` | Creates the `cars` and `inspections` tables. |
| `db/schema.rb` | The tables as they are now. Made by `db:migrate`. |
| `app/models/` | `Car` has many inspections. `Inspection` belongs to a car and has the validations. |
| `app/controllers/api/v1/inspections_controller.rb` | The `index`, `show` and `create` actions, and the 404. |
| `app/serializers/inspection_serializer.rb` | Chooses which fields go into the JSON. |
| `spec/` | The tests. |

## How it meets the checklist

- **NOT NULL, a foreign key and an index.** Every column except `notes` is `null: false`.
  `t.references :car, foreign_key: true` adds `car_id` with a foreign key to `cars`
  and an index on it. The index makes "find this car's inspections" fast.
- **422 for bad input, 404 for a missing car.** If `save` fails, the controller sends
  back the errors with status 422. If `Car.find` can't find the car, `rescue_from` sends
  a 404.
- **The list is paginated.** Use `?page=2` to get the next 10. The `meta` part says which
  page you're on, the total, and `next_page`, which is `null` on the last page.
- **Tests.** Request specs cover list, show and create, plus the 422 and the 404. All 5
  pass.
