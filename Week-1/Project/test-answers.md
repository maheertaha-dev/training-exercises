# Week 1 test answers

**1. A client retries a POST that timed out. What can go wrong, and how can the server make it safe?**

The first request might have worked. The timeout might only mean the reply never got back. If the client sends it again, the server does the work twice, for example two orders or two payments.

To make it safe, the client sends a unique ID with the request (an `Idempotency-Key` header) and reuses the same ID when it retries. The server saves each ID it has handled, along with the reply. If the same ID comes in again, the server sends back the saved reply and doesn't do the work again. A unique constraint in the database, such as "one order per cart", also stops duplicates.

**2. Which status code do you return for a missing record, a failed validation and a user without permission?**

- Missing record: **404**
- Failed validation: **422** (some APIs use 400)
- User without permission: **403** (use 401 if they aren't logged in at all)

**3. Write a SQL query for the number of available cars per dealer, only for dealers with more than five.**

```sql
SELECT d.id, d.name, COUNT(*) AS available_cars
FROM dealers d
JOIN cars c ON c.dealer_id = d.id
WHERE c.status = 'available'
GROUP BY d.id, d.name
HAVING COUNT(*) > 5;
```

`WHERE` picks the available cars, `GROUP BY` counts them per dealer, and `HAVING` keeps only dealers whose count is above five.

**4. Why can adding an index make inserts slower?**

An index is a separate sorted list that the database has to keep up to date. Every time you insert a row, the database writes the row and also adds it to every index on that table. A unique index also has to check for a duplicate first. Every extra index adds work to each insert.

**5. What does `[3, 1, 2].sort.map { |n| n * 2 }.select(&:even?)` return?**

`[2, 4, 6]`

Sorting gives `[1, 2, 3]`, doubling gives `[2, 4, 6]`, and all three are even, so `select` keeps them all.

**6. Which of these are truthy in Ruby: `0`, `""`, `nil`, `[]`, `false`?**

`0`, `""` and `[]` are truthy. In Ruby only `nil` and `false` are falsy. This is different from JavaScript, where `0` and `""` are falsy.

**7. Two buyers accept the same offer at the same moment. Which SQL stops both succeeding, and why isn't a transaction alone enough?**

Only accept the offer if it is still pending, all in one statement:

```sql
UPDATE offers
SET status = 'accepted', buyer_id = ?
WHERE id = ? AND status = 'pending';
```

Then check how many rows were updated. If it's 1, this buyer got the offer. If it's 0, someone else already took it. Another way is to lock the row first with `SELECT ... FOR UPDATE`, so the second buyer has to wait.

A transaction alone isn't enough. A transaction makes sure your changes all happen or none of them do, but it doesn't stop two transactions from running at the same time. Both buyers can read "pending", both think the offer is free, and both save "accepted".

**8. Why store prices as decimals, and which constraints would you put on a cars table?**

Floats can't store most decimal numbers exactly. For example, `0.1 + 0.2` gives `0.30000000000000004`. With money, those small errors add up. A decimal column, such as `DECIMAL(12,2)`, or storing whole cents as an integer keeps amounts exact.

Constraints for a cars table:

- `price`: `NOT NULL`, and must be greater than 0
- `vin`: `NOT NULL` and `UNIQUE`
- `dealer_id`: `NOT NULL`, a foreign key to `dealers`, with an index on it
- `make` and `model`: `NOT NULL`
- `year`: within a sensible range, for example 1950 to 2100
- `status`: `NOT NULL`, and only allowed values such as available, reserved or sold

**9. What is `Gemfile.lock` for, and what breaks if it isn't committed?**

`Gemfile.lock` records the exact version of every gem the project uses, including the gems those gems depend on. Everyone who installs the project gets exactly the same versions: you, your teammates, CI and production.

If it isn't committed, each machine installs whatever versions are newest at that moment. Different machines end up running different code, a gem update can break the app even though nobody changed anything, and you get "it works on my machine" bugs. Deploys that require a lockfile will also fail.

**10. Write an RSpec example that checks a method raises NotForSale.**

```ruby
RSpec.describe Car do
  it 'raises NotForSale when the car is already sold' do
    car = Car.new(status: :sold)

    expect { car.reserve!(buyer: 'Ali') }.to raise_error(Car::NotForSale)
  end
end
```

Use curly braces: `expect { ... }`. That way RSpec runs the code itself and can catch the error. With round brackets, `expect(car.reserve!)`, the error happens before RSpec can check for it, and the test crashes instead of passing.
