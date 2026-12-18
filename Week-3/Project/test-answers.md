# Week 3 test answers

**1. Trace a login from the form to a protected request: hashing, token or session, and how the next request is checked.**

1. The form sends the email and password to `POST /api/v1/login` over HTTPS.
2. We find the user by email. `user.authenticate(password)` hashes the password the same way with bcrypt (using the salt stored in `password_digest`) and compares it with the stored hash. The password itself is never stored.
3. If it matches, we send back a token. In this app it's a signed token made by `generate_token_for(:auth)`. It expires after a day and stops working if the password changes. (A browser app could use a session cookie instead.)
4. The client stores the token and sends it on every request: `Authorization: Bearer <token>`.
5. On the next request, a `before_action` reads the header and calls `User.find_by_token_for(:auth, token)`. That checks the signature and the expiry, then loads the user.
6. If there's no valid user, we return 401. If there is, it becomes `current_user`, and the action then checks what this user is allowed to see.

**2. Show an IDOR in a cars controller and fix it with a policy scope.**

IDOR means the user changes an id in the URL and gets someone else's record:

```ruby
def show
  car = Car.find(params[:id]) # any logged-in user can read any dealer's car
  render json: car
end
```

Fix: look the record up only inside the records this user may see.

```ruby
class CarPolicy
  class Scope
    def initialize(user, scope)
      @user = user
      @scope = scope
    end

    def resolve
      @scope.where(dealer_id: @user.dealer_id)
    end
  end
end

def show
  car = CarPolicy::Scope.new(current_user, Car).resolve.find(params[:id])
  render json: car
end
```

Another dealer's car isn't in the scope, so `find` raises `RecordNotFound` and the user gets a 404. It's a 404 and not a 403, so we don't even confirm the car exists. With Pundit this is `policy_scope(Car).find(params[:id])`.

**3. Two requests accept the same offer at once and both create an order. Explain why, and fix it two ways.**

Why: the code reads, then checks, then writes. Both requests read the offer while it's still `pending`. Both pass the check, and both create an order. Nothing stops the second one, because the check happened before the first one saved.

Fix 1, lock the row so the second request waits:

```ruby
offer.with_lock do # SELECT ... FOR UPDATE inside a transaction
  return render(status: :conflict) if offer.accepted?
  offer.update!(status: "accepted")
  Order.create!(offer: offer, amount: offer.amount)
end
```

The second request waits on the lock. Once the first one commits, `with_lock` reloads the offer, the second request sees `accepted`, and it returns 409.

Fix 2, have the database refuse the duplicate, with a unique index on `orders.offer_id`:

```ruby
add_index :orders, :offer_id, unique: true
```

```ruby
rescue ActiveRecord::RecordNotUnique
  render json: { error: "Offer already accepted" }, status: :conflict
```

(A third way is an atomic conditional update: `Offer.where(id: id, status: "pending").update_all(status: "accepted")` returns 1 for the winner and 0 for the loser.) The practical uses fixes 1 and 2 together.

**4. A dealers index runs 51 queries for 50 dealers. Explain why and fix it.**

That's an N+1: 1 query loads the 50 dealers, then each dealer runs one more query when we touch an association, for example `dealer.cars.count` in the JSON. That's 1 + 50 = 51.

Fix: load the association up front.

```ruby
dealers = Dealer.includes(:cars) # 2 queries in total
dealers.map { |d| { id: d.id, name: d.name, cars: d.cars.size } }
```

Use `size`, not `count`, because `count` always runs a new query. If you only need the number, use a counter cache (`belongs_to :dealer, counter_cache: true`) or a single grouped query, `Car.group(:dealer_id).count`. Turn on `strict_loading` so a future N+1 raises an error instead of slipping through.

**5. When do you use optimistic locking, and what should the API return when it fails?**

Use it when conflicts are rare and you don't want to hold a lock, for example two people editing the same car listing in a form. Add a `lock_version` integer column. Rails adds `WHERE lock_version = ?` to the update and bumps the number. If someone else saved first, nothing matches and Rails raises `ActiveRecord::StaleObjectError`.

The API should return **409 Conflict**, so the client knows to reload the record and try again:

```ruby
rescue_from ActiveRecord::StaleObjectError do
  render json: { error: "This record was changed by someone else. Reload and try again." }, status: :conflict
end
```

The client sends the `lock_version` it read along with the update.

**6. Write a `Rails.cache.fetch` for dealer stats that expires when any of the dealer's cars change.**

```ruby
class Car < ApplicationRecord
  belongs_to :dealer, touch: true # saving a car updates dealer.updated_at
end

def stats
  Rails.cache.fetch([dealer, "stats"], expires_in: 1.hour) do
    { cars: dealer.cars.count, average_price: dealer.cars.average(:price) }
  end
end
```

The key is built from the dealer's `cache_key_with_version`, which includes `updated_at`. Any car change touches the dealer, so the key changes and the old value is never read again. Without `touch`, you could use `[dealer.id, dealer.cars.maximum(:updated_at), dealer.cars.count]` as the key. (The count catches deleted cars.)

**7. Why should a job take an id, and how do you make a price-drop email job safe to retry?**

Pass an id, not the record, because the job runs later, maybe on another machine. The record has to be stored in the queue, and it may be out of date by the time the job runs. With an id, the job loads fresh data. If the record was deleted in the meantime, the job can just stop.

Safe to retry means running it twice does no harm. Record that the email was sent and check that before sending:

```ruby
class PriceDropEmailJob < ApplicationJob
  retry_on Net::OpenTimeout, wait: :polynomially_longer, attempts: 5

  def perform(car_id, new_price)
    car = Car.find_by(id: car_id) or return
    return if car.price != new_price # price changed again since; this email is stale

    car.watchers.find_each do |user|
      # The unique index on [user_id, car_id, price] means a retry can't send twice.
      PriceDropNotification.create!(user: user, car: car, price: new_price)
      PriceDropMailer.with(user: user, car: car).notify.deliver_now
    rescue ActiveRecord::RecordNotUnique
      next # already sent to this user
    end
  end
end
```

**8. Show an injectable query and two safe ways to write it.**

Unsafe, because the user's text goes straight into the SQL:

```ruby
Car.where("make = '#{params[:make]}'")
# params[:make] = "x' OR '1'='1" returns every car
```

Safe 1, a hash. Rails quotes the value:

```ruby
Car.where(make: params[:make])
```

Safe 2, a placeholder. The value is sent separately and quoted:

```ruby
Car.where("make = ?", params[:make])
Car.where("price < :max", max: params[:max_price])
```

For things that can't be placeholders, like a sort column, check them against an allow list: `order(%w[price created_at].include?(params[:sort]) ? params[:sort] : "created_at")`.

**9. A car search returns nothing for "Camry" although the car exists. Give two likely causes.**

1. **The car was never indexed, or the index is out of date.** It was created or changed in the database, but the reindex callback or job didn't run or failed, so OpenSearch doesn't have it. Check with `GET cars/_doc/<id>` and reindex.
2. **The field is mapped as `keyword`, not `text`.** A `keyword` field only matches the exact whole value, so `"Camry"` won't match `"Toyota Camry"` or `"camry"`. It needs to be `text` with an analyzer, which lowercases and splits into words, or the query should be a `match` and not a `term`.

Other causes: a filter in the query (wrong `dealer_id` or `status: available`) removes it, or the search is hitting the wrong index or alias.

**10. How do you change a field's type in a live OpenSearch index without downtime?**

You can't change a field's type on an existing index, so you build a new one and switch over:

1. The app always reads and writes through an **alias**, for example `cars`, which points at `cars_v1`.
2. Create `cars_v2` with the new mapping.
3. Copy the data in with the `_reindex` API, or with your own bulk reindex from the database. While it runs, write new changes to both indexes, or replay what changed since the copy started.
4. Check `cars_v2`: document counts, and a few test searches.
5. Move the alias in one atomic step:

   ```json
   POST _aliases
   { "actions": [
       { "remove": { "index": "cars_v1", "alias": "cars" } },
       { "add":    { "index": "cars_v2", "alias": "cars" } } ] }
   ```

6. Keep `cars_v1` for a while, so you can switch back, then delete it.
