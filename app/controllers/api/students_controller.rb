class Api::StudentsController < ApplicationController
  skip_before_action :verify_authenticity_token

  # GET /api/students
  def index
    students = Student.includes(:student_profile).order(:student_id)
    render json: students.map { |s| format_student(s) }
  end

  # GET /api/students/:id
  def show
    student = Student.includes(:student_profile)
                     .find_by(student_id: params[:id])
    if student
      render json: format_student(student)
    else
      render json: { error: 'Student not found' }, status: :not_found
    end
  end

  # POST /api/students
  def create
    raw_password = params[:ic_number] || 'student123'
    user = User.new(
      username: params[:email],
      password: BCrypt::Password.create(raw_password)
    )

    if user.save
      student = Student.new(
        user_id:      user.user_id,
        license_type: params[:license_type]
      )

      if student.save
        profile_attrs = {
          student_id: student.student_id,
          name:       params[:name],
          email:      params[:email],
          phone:      params[:phone]
        }
        # Add ic_number only if column exists
        if StudentProfile.column_names.include?('ic_number')
          profile_attrs[:ic_number] = params[:ic_number]
        end
        StudentProfile.create(profile_attrs)

        Progress.create(student_id: student.student_id)

        render json: {
          success:    true,
          message:    'Student registered successfully',
          student_id: student.student_id
        }, status: :created

      else
        user.destroy
        render json: {
          success: false,
          errors:  student.errors.full_messages
        }, status: :unprocessable_entity
      end

    else
      render json: {
        success: false,
        errors:  user.errors.full_messages
      }, status: :unprocessable_entity
    end
  end

  # PUT /api/students/:id
  def update
    student = Student.find_by(student_id: params[:id])

    unless student
      render json: { error: 'Student not found' }, status: :not_found
      return
    end

    # Update profile fields if provided
    profile = student.student_profile
    if profile && (params[:name] || params[:email] || params[:phone] || params[:ic_number])
      update_attrs = {
        name:  params[:name]  || profile.name,
        email: params[:email] || profile.email,
        phone: params[:phone] || profile.phone
      }
      if StudentProfile.column_names.include?('ic_number') && params[:ic_number].present?
        update_attrs[:ic_number] = params[:ic_number]
      end
      profile.update(update_attrs)
    end

    # Update license type if provided
    student.update(license_type: params[:license_type]) if params[:license_type]

    # Update users table — username (email) and password (IC number)
    user = User.find_by(user_id: student.user_id)
    if user
      user_attrs = {}

      # Update username (login email) if email changed
      if params[:email].present?
        user_attrs[:username] = params[:email]
      end

      # Update password if IC number changed
      if params[:ic_number].present?
        user_attrs[:password] = BCrypt::Password.create(params[:ic_number])
      elsif params[:password].present?
        user_attrs[:password] = BCrypt::Password.create(params[:password])
      end

      user.update(user_attrs) if user_attrs.any?
    end

    render json: {
      success: true,
      message: 'Student updated successfully'
    }

  rescue => e
    render json: {
      success: false,
      errors:  [e.message]
    }, status: :unprocessable_entity
  end

  # DELETE /api/students/:id
  def destroy
    student = Student.find_by(student_id: params[:id])

    unless student
      render json: { error: 'Student not found' }, status: :not_found
      return
    end

    begin
      # Delete in order: progress, bookings, profile, student, user
      Progress.where(student_id: student.student_id).destroy_all
      Booking.where(student_id: student.student_id).destroy_all
      StudentProfile.where(student_id: student.student_id).destroy_all
      user = User.find_by(user_id: student.user_id)
      student.destroy
      user&.destroy

      render json: {
        success: true,
        message: 'Student deleted successfully'
      }

    rescue => e
      render json: {
        success: false,
        errors:  [e.message]
      }, status: :unprocessable_entity
    end
  end

  private

  def format_student(s)
    {
      student_id:   s.student_id,
      user_id:      s.user_id,
      license_type: s.license_type,
      name:         s.student_profile&.name,
      email:        s.student_profile&.email,
      phone:        s.student_profile&.phone,
      ic_number:    s.student_profile&.ic_number
    }
  end


  # ── GET /api/students/:id/availability ─────────────────
  def get_availability
    profile = StudentProfile.find_by(student_id: params[:id])
    avail   = profile&.availability
    render json: { availability: avail ? JSON.parse(avail) : nil }
  rescue => e
    render json: { availability: nil }
  end

  # ── PUT /api/students/:id/availability ─────────────────
  def set_availability
    profile = StudentProfile.find_by(student_id: params[:id])
    return render json: { success: false, error: 'Profile not found' } unless profile
    profile.update!(availability: params[:availability].to_json)
    render json: { success: true }
  rescue => e
    render json: { success: false, errors: [e.message] }
  end

end