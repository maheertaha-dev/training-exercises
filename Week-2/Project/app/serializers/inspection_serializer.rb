# Picks which fields of an inspection are sent back as JSON.
class InspectionSerializer
  def initialize(inspection)
    @inspection = inspection
  end

  def as_json(*)
    {
      id: @inspection.id,
      car_id: @inspection.car_id,
      inspector_name: @inspection.inspector_name,
      status: @inspection.status,
      mileage: @inspection.mileage,
      notes: @inspection.notes,
      created_at: @inspection.created_at
    }
  end
end
