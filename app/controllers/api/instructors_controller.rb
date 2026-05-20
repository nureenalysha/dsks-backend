class Api::InstructorsController < ApplicationController
  skip_before_action :verify_authenticity_token

  # GET /api/instructors
  # Returns all instructors with their saved default availability
  def index
    instructors = Instructor.all.order(:instructor_id)
    render json: instructors.map { |i| format_instructor(i) }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # GET /api/instructors/:id
  def show
    instructor = Instructor.find_by(instructor_id: params[:id])
    return render json: { error: 'Not found' }, status: :not_found unless instructor
    render json: format_instructor(instructor)
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # PUT /api/instructors/:id/availability
  # Saves the instructor's permanent default weekly availability
  # Body: { days: [1,3,5], times: ["08:00","10:00"], class_type: "car", colour: "teal" }
  def set_availability
    instructor = Instructor.find_by(instructor_id: params[:id])
    return render json: { error: 'Instructor not found' }, status: :not_found unless instructor

    avail = {
      days:       params[:days]       || [],
      times:      params[:times]      || [],
      class_type: params[:class_type] || 'car',
      colour:     params[:colour]     || 'teal'
    }

    instructor.update!(default_availability: avail.to_json)
    render json: { success: true, instructor: format_instructor(instructor) }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  private

  def format_instructor(i)
    avail = nil
    if i.try(:default_availability).present?
      avail = i.default_availability.is_a?(String) ? JSON.parse(i.default_availability) : i.default_availability
    end
    {
      instructor_id:        i.instructor_id,
      name:                 i.name,
      availability:         i.try(:availability),
      default_availability: avail,
      created_at:           i.created_at
    }
  end
end