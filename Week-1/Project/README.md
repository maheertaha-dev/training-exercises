# Week 1 — Project: car stats CLI

A small Ruby command-line tool. It loads dealers and cars from CSV files into SQLite,
then prints:

- the average car price for each make
- the dealers that have no cars

The answers to the Week 1 test are in [test-answers.md](test-answers.md).

## How to run it

```bash
bundle install
bundle exec bin/car_stats data/dealers.csv data/cars.csv
```

## How to test it

```bash
bundle exec rspec
bundle exec rubocop
```

## Sample output

```
Skipped rows:
  dealers.csv line 7: name is blank
  cars.csv line 9: price is not a number
  cars.csv line 10: FOREIGN KEY constraint failed
  cars.csv line 11: make is blank
  cars.csv line 12: price is not a number
  cars.csv line 13: expected 4 values, got 3
  cars.csv line 14: broken quotes
  cars.csv line 15: CHECK constraint failed: price_cents > 0

Average price per make:
  BMW          2 cars      138125.50
  Honda        1 cars       48000.00
  Nissan       1 cars      310000.00
  Toyota       3 cars      109133.50

Dealers with no cars:
  Old Town Auto House
  Sunrise Garage
```

The sample CSV files contain some bad rows on purpose, to show that they get skipped.

## Files

| File | What it does |
|---|---|
| `bin/car_stats` | The script you run. It checks the arguments, loads the files and prints the results. |
| `lib/car_stats.rb` | The `CarStats` class: it creates the tables, loads the CSV files and runs the two queries. |
| `spec/car_stats_spec.rb` | The RSpec tests. |
| `data/` | Sample CSV files. |
| `Gemfile` / `Gemfile.lock` | The gems the project uses, with their exact versions. |
| `.rubocop.yml` | RuboCop settings. |

## How it meets the checklist

- **Runs with `bundle exec` and has a committed `Gemfile.lock`.**
- **The SQL uses a JOIN and a GROUP BY.** `average_price_by_make` uses `GROUP BY make`.
  `dealers_without_cars` uses `LEFT JOIN`: it keeps every dealer, and a dealer with no
  matching car gets `NULL` for the car columns. `WHERE cars.id IS NULL` keeps only those
  dealers.
- **The table has the indexes the queries need.**
  - `cars (dealer_id)` speeds up the join. SQLite does not index foreign keys for you.
  - `cars (make, price_cents)` speeds up the GROUP BY. Both columns are in the index, so
    SQLite never needs to read the table itself.
- **Bad rows are reported and skipped, not crashed on.** Each line is loaded inside a
  `rescue`. If a line is bad, the reason and the line number are saved, and loading
  carries on with the next line. There are two kinds of check:
  - Ruby checks that values can be read at all (blank, not a number, broken quotes).
  - The database checks the rules: price above 0, dealer exists, name is unique.
- **At least four RSpec examples pass, and RuboCop is clean.**

## Notes

- **Prices are stored as whole cents** (`52500.50` is saved as `5250050`). Floats can't
  hold most decimal values exactly, so money stored as floats can be rounded wrongly.
- **SQLite does not check foreign keys unless you ask.** The code turns them on with
  `PRAGMA foreign_keys = ON`.
- **Each file is loaded in one transaction.** This is much faster than saving every row
  on its own.
