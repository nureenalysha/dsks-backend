class Api::BookingsController < ApplicationController
  skip_before_action :verify_authenticity_token

  # ── GET /api/bookings ────────────────────────────────────
  def index
    bookings = Booking.joins(schedule: :instructor)
                      .joins("LEFT JOIN student_profile ON student_profile.student_id = bookings.student_id")
                      .order('bookings.created_at DESC')
                      .select('bookings.*, student_profile.name AS student_name,
                               schedules.schedule_date, schedules.time_slot,
                               schedules.class_type, instructors.name AS instructor_name')
    render json: bookings.map { |b| format_booking(b) }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # ── GET /api/bookings/student/:id ────────────────────────
  def student_bookings
    bookings = Booking
                 .joins(schedule: :instructor)
                 .where(student_id: params[:id])
                 .order('schedules.schedule_date ASC, schedules.time_slot ASC')
                 .select('bookings.*, schedules.schedule_date,
                          schedules.time_slot, schedules.class_type,
                          instructors.name AS instructor_name')
    render json: bookings.map { |b| format_booking(b) }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # ── GET /api/bookings/waitlist ───────────────────────────
  def waitlist
    week_start = params[:week_start] ? Date.parse(params[:week_start]) : Date.today.beginning_of_week(:monday)
    week_end   = week_start + 6.days
    result     = AutoScheduler.get_waitlisted_students(week_start, week_end)
    render json: result.map { |item|
      {
        student_id:     item[:student].student_id,
        student_name:   item[:student].student_profile&.name || 'Unknown',
        score:          item[:score],
        priority:       item[:priority],
        stage:          item[:stage],
        reasons:        item[:reasons],
        reason_no_slot: item[:reason_no_slot]
      }
    }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # ── GET /api/bookings/dashboard_stats ───────────────────
  def dashboard_stats
    week_start = params[:week_start] ? Date.parse(params[:week_start]) : Date.today.beginning_of_week(:monday)
    result     = AutoScheduler.dashboard_stats(week_start: week_start)
    render json: result
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # ── POST /api/bookings ───────────────────────────────────
  def create
    schedule   = Schedule.find_by(schedule_id: params[:schedule_id])
    return render json: { success: false, error: 'Slot not found' } unless schedule

    student_id = params[:student_id].to_i

    # Check duplicate booking on same date
    duplicate = Booking.joins(:schedule)
                       .where(student_id: student_id, status: 'confirmed')
                       .where(schedules: { schedule_date: schedule.schedule_date })
                       .first
    return render json: { success: false, error: 'You already have a booking on this date.' } if duplicate

    # Check slot capacity
    existing = Booking.where(schedule_id: schedule.schedule_id, status: 'confirmed')
    if existing.count >= 3
      return render json: { success: false, full: true, error: 'This slot is full.',
                            suggestion: find_next_available(schedule) }
    end

    # Same-second tie-breaker
    recent = Booking.where(schedule_id: schedule.schedule_id)
                    .where('created_at >= ?', 2.seconds.ago)
                    .where(status: 'confirmed')
    if recent.any?
      new_score    = AutoScheduler.calculate_score(Student.find_by(student_id: student_id),
                       Progress.find_by(student_id: student_id))[:score] rescue 0
      recent_score = recent.map { |b|
        AutoScheduler.calculate_score(Student.find_by(student_id: b.student_id),
          Progress.find_by(student_id: b.student_id))[:score] rescue 0
      }.max || 0
      if recent_score >= new_score && existing.count >= 3
        return render json: { success: false, full: true, error: 'This slot is full.',
                              suggestion: find_next_available(schedule) }
      end
    end

    # Create confirmed booking
    attrs = { student_id: student_id, schedule_id: schedule.schedule_id,
              status: 'confirmed', booking_date: Date.today }
    attrs[:notes] = "Self-booked on #{Date.today}" if Booking.column_names.include?('notes')
    booking = Booking.create!(attrs)

    new_count = Booking.where(schedule_id: schedule.schedule_id, status: 'confirmed').count
    schedule.update!(is_available: false) if new_count >= 3

    # Send booking confirmation email
    begin
      profile = StudentProfile.find_by(student_id: student_id)
      if profile&.email
        # Debug log to see exact time_slot format
        Rails.logger.info "DEBUG time_slot raw: #{schedule.time_slot.inspect} class: #{schedule.time_slot.class}"
        
        raw_time = schedule.time_slot.to_s
        Rails.logger.info "DEBUG time_slot to_s: #{raw_time.inspect}"

        time_str = if raw_time.include?('T')
          raw_time.match(/T(\d{2}:\d{2})/)&.[](1) || raw_time
        elsif raw_time.include?(' ')
          raw_time.match(/\s(\d{2}:\d{2})/)&.[](1) || raw_time
        else
          raw_time[0,5]
        end

        Rails.logger.info "DEBUG time_str extracted: #{time_str.inspect}"

        StudentMailer.booking_confirmation({
          student_name:    profile.name,
          student_email:   profile.email,
          schedule_date:   schedule.schedule_date,
          time_slot:       time_str,
          class_type:      schedule.class_type,
          instructor_name: Instructor.find_by(instructor_id: schedule.instructor_id)&.name || '--'
        })
      end
    rescue => e
      Rails.logger.error "Confirmation email error: #{e.message}"
    end

    render json: { success: true, booking: format_booking(booking) }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  # ── PUT /api/bookings/:id ────────────────────────────────
  def update
    booking = Booking.find_by(booking_id: params[:id]) ||
              Booking.find_by(id: params[:id])

    unless booking
      render json: { success: false, errors: ['Booking not found'] }, status: :not_found
      return
    end

    old_status = booking.status
    booking.update!(status: params[:status])

    if params[:status] == 'cancelled' && old_status != 'cancelled'
      schedule = Schedule.find_by(schedule_id: booking.schedule_id)
      schedule&.update!(is_available: true)
    end

    render json: { success: true, booking: format_booking(booking) }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  # ── POST /api/bookings/auto_schedule ────────────────────
  def auto_schedule
    week_start = params[:week_start] ? Date.parse(params[:week_start]) : Date.today.beginning_of_week(:monday)
    result     = AutoScheduler.run(week_start: week_start)
    render json: result
  rescue => e
    Rails.logger.error "AutoScheduler error: #{e.message}\n#{e.backtrace.first(5).join("\n")}"
    render json: { success: false, error: e.message }, status: :unprocessable_entity
  end

  # ── POST /api/bookings/fill_empty_slots ─────────────────
  def fill_empty_slots
    week_start = params[:week_start] ? Date.parse(params[:week_start]) : Date.today.beginning_of_week(:monday)
    result     = AutoScheduler.fill_empty_slots(week_start: week_start)
    render json: result
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  # ─────────────────────────────────────────────────────────
  private
  # ─────────────────────────────────────────────────────────

  def find_next_available(current_schedule)
    next_slot = Schedule
      .joins(:instructor)
      .where('schedule_date >= ?', current_schedule.schedule_date)
      .where(class_type: current_schedule.class_type)
      .where('schedules.schedule_id != ?', current_schedule.schedule_id)
      .order(:schedule_date, :time_slot)
      .select('schedules.*, instructors.name AS instructor_name')
      .find { |s| Booking.where(schedule_id: s.schedule_id, status: 'confirmed').count < 3 }

    return nil unless next_slot
    { schedule_id: next_slot.schedule_id, date: next_slot.schedule_date,
      time: next_slot.time_slot, instructor: next_slot.try(:instructor_name) || 'Unknown' }
  end

  def format_booking(b)
    raw_time = b.try(:time_slot).to_s
    time_str = if raw_time.include?('T') || raw_time.include?(' ')
                 match = raw_time.match(/(\d{2}:\d{2}):\d{2}/)
                 match ? match[1] : raw_time[0,5]
               else
                 raw_time[0,5]
               end
    {
      booking_id:      b.booking_id || b.id,
      student_id:      b.student_id,
      student_name:    b.try(:student_name) || 'Unknown',
      schedule_id:     b.schedule_id,
      schedule_date:   b.try(:schedule_date)&.to_s&.[](0,10),
      booking_date:    b.try(:booking_date)&.to_s,
      time_slot:       time_str,
      class_type:      b.try(:class_type),
      instructor_name: b.try(:instructor_name) || 'Unknown',
      status:          b.status,
      notes:           b.try(:notes),
      created_at:      b.created_at
    }
  end
end