module Api
  module V1
    class InspectionsController < ActionController::API
      before_action :set_car

      # If find() can't find the record, send a 404 instead of crashing.
      rescue_from ActiveRecord::RecordNotFound do
        render json: { error: "Not found" }, status: :not_found
      end

      # GET /api/v1/cars/:car_id/inspections?page=1
      def index
        page = [ params[:page].to_i, 1 ].max
        per_page = 10

        inspections = @car.inspections.order(created_at: :desc).offset((page - 1) * per_page).limit(per_page)
        total = @car.inspections.count

        render json: {
          inspections: inspections.map { |inspection| InspectionSerializer.new(inspection) },
          meta: {
            page: page,
            per_page: per_page,
            total: total,
            next_page: page * per_page < total ? page + 1 : nil
          }
        }
      end

      # GET /api/v1/cars/:car_id/inspections/:id
      def show
        inspection = @car.inspections.find(params[:id])
        render json: InspectionSerializer.new(inspection)
      end

      # POST /api/v1/cars/:car_id/inspections
      def create
        inspection = @car.inspections.new(inspection_params)

        if inspection.save
          render json: InspectionSerializer.new(inspection), status: :created
        else
          render json: { errors: inspection.errors }, status: :unprocessable_content
        end
      end

      private

      def set_car
        @car = Car.find(params[:car_id])
      end

      def inspection_params
        params.require(:inspection).permit(:inspector_name, :status, :mileage, :notes)
      end
    end
  end
end
