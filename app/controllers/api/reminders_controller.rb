# app/controllers/api/reminders_controller.rb
class Api::RemindersController < ApplicationController
  skip_before_action :verify_authenticity_token

  # POST /api/send_reminders
  # Called by cron-job.org every day at 8AM
  def send_reminders
    # Secret key check to prevent unauthorized access
    secret = request.headers['X-Cron-Secret'] || params[:secret]
    unless secret == ENV['CRON_SECRET']
      render json: { success: false, error: 'Unauthorized' }, status: :unauthorized
      return
    end

    today        = Date.today
    reminder_date = today + 3.days

    # Find all confirmed bookings for 3 days from now
    bookings = Booking.joins(:schedule)
                      .joins("JOIN students ON students.student_id = bookings.student_id")
                      .joins("JOIN student_profile ON student_profile.student_id = students.student_id")
                      .joins("JOIN instructors ON instructors.instructor_id = schedules.instructor_id")
                      .where(status: 'confirmed')
                      .where(schedules: { schedule_date: reminder_date })
                      .select(
                        'bookings.booking_id',
                        'bookings.student_id',
                        'student_profile.name AS student_name',
                        'student_profile.email AS student_email',
                        'schedules.schedule_date',
                        'schedules.time_slot',
                        'schedules.class_type',
                        'instructors.name AS instructor_name'
                      )

    sent_count = 0
    bookings.each do |b|
      StudentMailer.class_reminder({
        student_name:   b.student_name,
        student_email:  b.student_email,
        schedule_date:  b.schedule_date,
        time_slot:      b.time_slot,
        instructor_name: b.instructor_name,
        days_until:     3
      })
      sent_count += 1
    end

    Rails.logger.info "Reminders sent: #{sent_count} for #{reminder_date}"
    render json: {
      success: true,
      date:    reminder_date.to_s,
      sent:    sent_count,
      message: "#{sent_count} reminder email#{sent_count == 1 ? '' : 's'} sent for #{reminder_date}"
    }

  rescue => e
    Rails.logger.error "send_reminders error: #{e.message}"
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end
end