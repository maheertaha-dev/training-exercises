# Week 3 — Practical: Dealer dashboard API

A small Rails API. A dealer has users, cars, and offers on those cars. Users log in to
get a token. With it, they can see their own dealer's dashboard and accept offers.
Accepting an offer creates an order.

The answers to the Week 3 test are in [test-answers.md](test-answers.md).

## Endpoints

| Method | URL | What it does |
|---|---|---|
| POST | `/api/v1/login` | Checks email and password, returns a token |
| GET | `/api/v1/dealers/:id/dashboard` | The dealer's stats. Login needed, own dealer only |
| POST | `/api/v1/offers/:id/accept` | Accepts an offer and creates an order. Safe when two requests race |

## How to run it

Needs Ruby 3.4.13 (see `.ruby-version`).

```bash
bundle install
bundle exec rake db:migrate
bundle exec ruby -e 'require "./config/application"; d = Dealer.create!(name: "Fast Cars"); User.create!(dealer: d, email: "ali@fastcars.test", password: "secret123"); Car.create!(dealer: d, make: "Toyota", model: "Camry", price: 50000).offers.create!(amount: 48000)'
bundle exec puma -p 3000
```

The third line adds a dealer, a user, a car and an offer, so there's something to look at.

## How to test it

```bash
bundle exec rspec
```

```bash
bundle exec brakeman
```

## Sample requests

Log in:

```bash
curl -X POST localhost:3000/api/v1/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"ali@fastcars.test","password":"secret123"}'
```

```json
{ "token": "eyJfcmFpbHMiOnsi..." }
```

Dashboard, with the token:

```bash
curl localhost:3000/api/v1/dealers/1/dashboard -H "Authorization: Bearer <token>"
```

```json
{
  "dealer": { "id": 1, "name": "Fast Cars" },
  "cars_total": 1,
  "cars_by_status": { "available": 1 },
  "average_price": 50000.0,
  "pending_offers": 1,
  "recent_cars": [ { "id": 1, "make": "Toyota", "model": "Camry", "price": 50000.0, "status": "available", "offers_count": 1 } ]
}
```

Accept an offer:

```bash
curl -X POST localhost:3000/api/v1/offers/1/accept -H "Authorization: Bearer <token>"
```

```json
{ "order": { "id": 1, "offer_id": 1, "car_id": 1, "amount": 48000.0 } }
```

| Case | Status | Body |
|---|---|---|
| No token, or a bad one | 401 | `{ "error": "Unauthorized" }` |
| Another dealer's user | 404 | `{ "error": "Not found" }` |
| Offer already accepted | 409 | `{ "error": "Offer already accepted" }` |

## Files

| File | What it does |
|---|---|
| `Gemfile` / `Gemfile.lock` | The gems: rails, sqlite3, puma, bcrypt, rspec-rails, brakeman. |
| `config/application.rb` | Sets up the Rails app. Uses an in-memory cache, in tests too. |
| `config/routes.rb` | The login, dashboard and accept routes. |
| `db/migrate/` | One migration that creates `dealers`, `users`, `cars`, `offers` and `orders`. |
| `app/models/` | `User` has the password and the login token. `Car` and `Offer` use `touch: true`. |
| `app/controllers/api/v1/base_controller.rb` | Checks the token on every request (401), and turns not-found into 404. |
| `app/controllers/api/v1/sessions_controller.rb` | Login. |
| `app/controllers/api/v1/dealers_controller.rb` | The dashboard: own dealer only, stats, cache. |
| `app/controllers/api/v1/offers_controller.rb` | Accepting an offer: own dealer only, with the lock. |
| `spec/` | The tests. |

## How it meets the checklist

- **Another dealer's user gets 404, and a logged-out request gets 401.** `BaseController`
  reads `Authorization: Bearer <token>` and finds the user with
  `User.find_by_token_for(:auth, token)`. With no valid user it returns 401. The
  dashboard looks the dealer up only among the user's own dealer
  (`Dealer.where(id: current_user.dealer_id)`), which is a policy scope. Any other id raises `RecordNotFound`, which becomes a 404. Accepting
  an offer works the same way: it only looks at offers on the user's own cars.
- **strict_loading is on for the dashboard, and the specs pass with it.** The dealer and
  the cars are loaded with `.strict_loading`, so loading each car's offers one at a time
  raises an error instead of running a query per car. `includes(:offers)` loads them all
  in one query. One spec checks the error is raised. Another checks the dashboard runs
  the same number of queries for 2 cars as for 10.
- **The stats cache expires when a car changes.** `Rails.cache.fetch([dealer, "dashboard_stats"])`
  uses the dealer's `updated_at` in the key. `Car belongs_to :dealer, touch: true` (and
  `Offer belongs_to :car, touch: true`) means any car or offer change updates the dealer,
  so the key changes. One spec checks the second request only runs the 2 login and
  dealer queries. Another changes a car's price and sees the new average.
- **A spec races two accepts and only one order is created.** Two threads, each with its
  own session and database connection, post the accept at the same moment. The spec
  checks one gets 201, the other gets 409, and there is exactly one order. Two things
  protect it:
  1. `offer.with_lock` makes the second request wait, then re-read the offer and see
     it's already accepted. On Postgres this is `SELECT ... FOR UPDATE`. On SQLite, Rails
     starts the transaction with `BEGIN IMMEDIATE`, which locks the whole database for
     writing, so it has the same effect.
  2. A unique index on `orders.offer_id`. If a second order ever slipped past the lock,
     the database would refuse it, and we return 409.

  To check the spec really catches the race, I took out the lock and the rescue. It
  failed with `[201, 500]`: both requests got past the check, and the unique index
  stopped the second order.
- **Brakeman is clean.** `bundle exec brakeman` reports 0 warnings. On Ruby 3.3.3 it flagged
  the Ruby version itself (a known security problem), so this project uses 3.4.13.
- **Tests.** 16 request specs in two files: the dashboard (login, auth, N+1, caching) and
  accepting an offer (auth, 409, the race). All pass.
