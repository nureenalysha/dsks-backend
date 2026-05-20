class Api::AuthController < ApplicationController
  skip_before_action :verify_authenticity_token

  # POST /api/login
  def login
    user = User.find_by(username: params[:username])

    # BCrypt comparison — works for both hashed and plain text passwords
    password_match = begin
      BCrypt::Password.new(user.password).is_password?(params[:password])
    rescue BCrypt::Errors::InvalidHash
      # Fallback for plain text passwords not yet migrated
      user.password == params[:password]
    end if user

    if user && password_match
      admin   = Admin.find_by(user_id: user.user_id)
      student = Student.find_by(user_id: user.user_id)

      if admin
        render json: {
          success:      true,
          user_id:      user.user_id,
          student_id:   nil,
          username:     user.username,
          name:         'Admin',
          role:         'admin',
          license_type: nil
        }, status: :ok

      elsif student
        profile = StudentProfile.find_by(student_id: student.student_id)
        render json: {
          success:      true,
          user_id:      user.user_id,
          student_id:   student.student_id,
          username:     user.username,
          name:         profile&.name || 'Student',
          role:         'student',
          license_type: student.license_type || 'car'
        }, status: :ok

      else
        render json: {
          success: false,
          message: 'User role not found'
        }, status: :unauthorized
      end

    else
      render json: {
        success: false,
        message: 'Invalid username or password'
      }, status: :unauthorized
    end
  end

  # DELETE /api/logout
  def logout
    render json: { success: true, message: 'Logged out successfully' }, status: :ok
  end
end