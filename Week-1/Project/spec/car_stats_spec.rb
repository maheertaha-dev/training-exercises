# frozen_string_literal: true

require 'tmpdir'
require_relative '../lib/car_stats'

RSpec.describe CarStats do
  # Load the sample CSV files from the data folder before every example.
  let(:stats) do
    stats = described_class.new
    stats.load_dealers(File.join(__dir__, '..', 'data', 'dealers.csv'))
    stats.load_cars(File.join(__dir__, '..', 'data', 'cars.csv'))
    stats
  end

  it 'works out the average price per make' do
    expect(stats.average_price_by_make).to eq([
                                                ['BMW', 2, 138_125.5],
                                                ['Honda', 1, 48_000.0],
                                                ['Nissan', 1, 310_000.0],
                                                ['Toyota', 3, 109_133.5]
                                              ])
  end

  it 'lists the dealers that have no cars' do
    expect(stats.dealers_without_cars).to eq(['Old Town Auto House', 'Sunrise Garage'])
  end

  it 'skips bad rows and says why' do
    expect(stats.errors).to eq([
                                 'dealers.csv line 7: name is blank',
                                 'cars.csv line 9: price is not a number',
                                 'cars.csv line 10: FOREIGN KEY constraint failed',
                                 'cars.csv line 11: make is blank',
                                 'cars.csv line 12: price is not a number',
                                 'cars.csv line 13: expected 4 values, got 3',
                                 'cars.csv line 14: broken quotes',
                                 'cars.csv line 15: CHECK constraint failed: price_cents > 0'
                               ])
  end

  it 'stores prices as whole cents' do
    stats = described_class.new
    stats.load_dealers(File.join(__dir__, '..', 'data', 'dealers.csv'))

    file = File.join(Dir.tmpdir, 'one_car.csv')
    File.write(file, "dealer_id,make,model,price\n1,Kia,Rio,0.10\n1,Kia,Picanto,0.20\n")
    stats.load_cars(file)

    expect(stats.average_price_by_make).to eq([['Kia', 2, 0.15]])
  end
end
