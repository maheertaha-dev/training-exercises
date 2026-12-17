# frozen_string_literal: true

require 'csv'
require 'sqlite3'

# Loads dealers and cars from CSV files into a SQLite database
# and answers two questions about them.
class CarStats
  SCHEMA = <<~SQL
    CREATE TABLE dealers (
      id   INTEGER PRIMARY KEY,
      name TEXT NOT NULL UNIQUE
    );

    CREATE TABLE cars (
      id          INTEGER PRIMARY KEY,
      dealer_id   INTEGER NOT NULL REFERENCES dealers (id),
      make        TEXT NOT NULL,
      model       TEXT NOT NULL,
      price_cents INTEGER NOT NULL CHECK (price_cents > 0)
    );

    -- Used by the LEFT JOIN in dealers_without_cars
    CREATE INDEX index_cars_on_dealer_id ON cars (dealer_id);

    -- Used by the GROUP BY in average_price_by_make
    CREATE INDEX index_cars_on_make_and_price ON cars (make, price_cents);
  SQL

  # Every skipped row ends up here, e.g. "cars.csv line 4: price is not a number"
  attr_reader :errors

  def initialize
    @db = SQLite3::Database.new(':memory:')
    @db.execute('PRAGMA foreign_keys = ON') # SQLite does not check foreign keys unless we ask
    @db.execute_batch(SCHEMA)
    @errors = []
  end

  def load_dealers(path)
    each_row(path) do |row|
      @db.execute('INSERT INTO dealers (id, name) VALUES (?, ?)',
                  [whole_number(row['id'], 'id'), text(row['name'], 'name')])
    end
  end

  def load_cars(path)
    each_row(path) do |row|
      @db.execute('INSERT INTO cars (dealer_id, make, model, price_cents) VALUES (?, ?, ?, ?)',
                  [whole_number(row['dealer_id'], 'dealer_id'), text(row['make'], 'make'),
                   text(row['model'], 'model'), price_in_cents(row['price'])])
    end
  end

  # Returns rows like ["BMW", 2, 138125.5]
  # We round to whole cents first, then divide by 100. Rounding after the
  # division would round a float, and 138125.495 would come out as .49.
  def average_price_by_make
    @db.execute(<<~SQL)
      SELECT make, COUNT(*), ROUND(AVG(price_cents)) / 100.0
      FROM cars
      GROUP BY make
      ORDER BY make
    SQL
  end

  # Returns names like ["Sunrise Garage"]
  def dealers_without_cars
    rows = @db.execute(<<~SQL)
      SELECT dealers.name
      FROM dealers
      LEFT JOIN cars ON cars.dealer_id = dealers.id
      WHERE cars.id IS NULL
      ORDER BY dealers.name
    SQL
    rows.map(&:first)
  end

  private

  # Reads a CSV file one line at a time and yields each line as a hash,
  # e.g. { "make" => "BMW", ... }. If a line is bad we write down why
  # and move on to the next line instead of crashing.
  def each_row(path)
    lines = File.readlines(path, chomp: true)
    headers = lines.shift.split(',')

    @db.transaction do
      lines.each.with_index(2) do |line, line_number|
        yield row_hash(headers, line) unless line.strip.empty?
      rescue ArgumentError, SQLite3::ConstraintException => e
        @errors << "#{File.basename(path)} line #{line_number}: #{e.message}"
      end
    end
  end

  def row_hash(headers, line)
    values = CSV.parse_line(line)
    raise ArgumentError, "expected #{headers.size} values, got #{values.size}" if values.size != headers.size

    headers.zip(values).to_h
  rescue CSV::MalformedCSVError
    raise ArgumentError, 'broken quotes'
  end

  def text(value, name)
    raise ArgumentError, "#{name} is blank" if value.to_s.strip.empty?

    value.strip
  end

  def whole_number(value, name)
    raise ArgumentError, "#{name} is not a whole number" unless value.to_s.match?(/\A\d+\z/)

    value.to_i
  end

  # "52500.50" becomes 5250050. We store whole cents so money is never rounded wrongly.
  def price_in_cents(value)
    raise ArgumentError, 'price is not a number' unless value.to_s.match?(/\A\d+(\.\d{1,2})?\z/)

    (value.to_f * 100).round
  end
end
