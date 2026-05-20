class Api::SchedulesController < ApplicationController
  skip_before_action :verify_authenticity_token

  # Fixed driving school rules — Cars only (D and DA)
  WORKING_DAYS  = [1, 2, 4, 6, 0]   # Mon=1, Tue=2, Thu=4, Sat=6, Sun=0
  WORKING_SLOTS = ['09:00', '11:00', '14:00']
  MAX_PER_SLOT  = 3
  KPP02_TOTAL   = 5.5   # hours for Car D and DA
  KPP03_TOTAL   = 10.0  # hours for Car D and DA
  
  # GET /api/schedules?week_start=...
  def index
    week_start = params[:week_start] ? Date.parse(params[:week_start]) : Date.today.beginning_of_week(:monday)
    week_end   = week_start + 6.days

    # Auto-generate missing slots for this week (including Sunday)
    auto_generate_slots(week_start, week_end)

    schedules = Schedule
                  .joins(:instructor)
                  .where(schedule_date: week_start..week_end)
                  .order(:schedule_date, :time_slot)
                  .select('schedules.*, instructors.name AS instructor_name')

    # Load bookings with full student info for each slot
    schedule_ids   = schedules.map(&:schedule_id)
    bookings       = Booking
                       .joins("LEFT JOIN student_profile ON student_profile.student_id = bookings.student_id")
                       .joins("LEFT JOIN students ON students.student_id = bookings.student_id")
                       .where(schedule_id: schedule_ids, status: ['confirmed','pending'])
                       .select('bookings.booking_id, bookings.schedule_id, bookings.student_id,
                                bookings.status, bookings.booking_date,
                                student_profile.name AS student_name,
                                student_profile.phone AS student_phone,
                                students.license_type AS license_type')

    # Group bookings by schedule_id
    bookings_by_slot = {}
    bookings.each do |b|
      bookings_by_slot[b.schedule_id] ||= []
      bookings_by_slot[b.schedule_id] << {
        booking_id:   b.booking_id,
        student_id:   b.student_id,
        name:         b.student_name || 'Unknown',
        phone:        b.student_phone || '—',
        license_type: b.license_type || '—',
        status:       b.status
      }
    end

    render json: schedules.map { |s|
      format_schedule(s).merge(
        bookings:   bookings_by_slot[s.schedule_id] || [],
        booked_count: (bookings_by_slot[s.schedule_id] || []).length,
        capacity:   MAX_PER_SLOT
      )
    }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # GET /api/schedules/available
  def available
    from_date = params[:from] ? Date.parse(params[:from]) : Date.today
    to_date   = params[:to]   ? Date.parse(params[:to])   : Date.today + 60.days

    # Auto-generate silently if no slots exist
    existing = Schedule.where(schedule_date: from_date..to_date).count
    auto_generate_slots(from_date, to_date) if existing == 0

    schedules = Schedule
                  .joins(:instructor)
                  .where(schedule_date: from_date..to_date)
                  .order(:schedule_date, :time_slot)
                  .select('schedules.*, instructors.name AS instructor_name')

    booking_counts = Booking
                       .where(schedule_id: schedules.map(&:schedule_id), status: ['confirmed','pending'])
                       .group(:schedule_id).count

    result = schedules.map do |s|
      booked   = booking_counts[s.schedule_id] || 0
      capacity = MAX_PER_SLOT
      {
        schedule_id:   s.schedule_id,
        date:          s.schedule_date,
        time:          s.time_slot,
        instructor:    s.try(:instructor_name) || 'Unknown',
        instructor_id: s.instructor_id,
        class_type:    s.class_type,
        is_available:  booked < capacity,
        booked:        booked,
        capacity:      capacity,
        spots_left:    [capacity - booked, 0].max,
        colour:        s.try(:colour) || 'teal'
      }
    end

    render json: result
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # GET /api/schedules/calendar_availability?from=...&to=...
  # Returns day-level availability summary for calendar highlighting
  def calendar_availability
    from_date = params[:from] ? Date.parse(params[:from]) : Date.today
    to_date   = params[:to]   ? Date.parse(params[:to])   : Date.today + 60.days

    # Auto-generate slots silently if none exist in this range
    existing = Schedule.where(schedule_date: from_date..to_date).count
    if existing == 0
      auto_generate_slots(from_date, to_date)
    end

    schedules = Schedule
                  .where(schedule_date: from_date..to_date)
                  .order(:schedule_date)

    booking_counts = Booking
                       .where(schedule_id: schedules.map(&:schedule_id), status: ['confirmed','pending'])
                       .group(:schedule_id).count

    by_date = {}
    schedules.each do |s|
      date_str = s.schedule_date.to_s
      by_date[date_str] ||= { total_spots: 0, booked: 0 }
      booked = booking_counts[s.schedule_id] || 0
      by_date[date_str][:total_spots] += MAX_PER_SLOT
      by_date[date_str][:booked]      += booked
    end

    result = by_date.map do |date_str, data|
      available  = data[:total_spots] - data[:booked]
      pct_booked = data[:total_spots] > 0 ? (data[:booked].to_f / data[:total_spots] * 100).round : 100
      status = if available == 0 then 'full'
               elsif pct_booked >= 66 then 'almost_full'
               else 'available' end
      { date: date_str, status: status, spots_left: available, total: data[:total_spots] }
    end

    render json: result
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # POST /api/schedules/generate_from_defaults
  # Uses fixed school constants — no setup needed
  def generate_from_defaults
    week_start = params[:week_start] ? Date.parse(params[:week_start]) : Date.today.beginning_of_week(:monday)
    weeks      = (params[:weeks] || 8).to_i
    end_date   = week_start + (weeks * 7).days
    instructors = Instructor.all.order(:instructor_id)
    return render json: { success: false, error: 'No instructors found.' } if instructors.empty?

    colours = %w[teal amber blue green purple]
    created = 0
    skipped = 0

    instructors.each_with_index do |instructor, idx|
      colour = colours[idx % colours.length]
      current = week_start
      while current <= end_date
        day_num = current.wday  # 0=Sun,1=Mon,2=Tue,3=Wed,4=Thu,5=Fri,6=Sat
        if WORKING_DAYS.include?(day_num)
          WORKING_SLOTS.each do |time_str|
            if Schedule.find_by(instructor_id: instructor.instructor_id, schedule_date: current, time_slot: time_str)
              skipped += 1
            else
              attrs = {
                instructor_id: instructor.instructor_id,
                schedule_date: current,
                time_slot:     time_str,
                class_type:    'car',
                is_available:  true
              }
              # Add colour only if column exists
              attrs[:colour] = colour if Schedule.column_names.include?('colour')
              Schedule.create!(attrs)
              created += 1
            end
          end
        end
        current += 1.day
      end
    end

    render json: {
      success: true, created: created, skipped: skipped,
      message: "Generated #{created} slot#{created==1?'':'s'} across #{weeks} weeks#{skipped>0?" (#{skipped} already existed)":''}"
    }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end


  # POST /api/schedules/generate (manual override — kept for compatibility)
  def generate
    week_start   = Date.parse(params[:week_start])
    availability = params[:availability]
    return render json: { success: false, errors: ['No availability'] } unless availability.present?

    created = 0
    colours = %w[teal amber blue green purple]
    idx     = 0

    availability.each do |instructor_id_str, config|
      instructor_id = instructor_id_str.to_i
      instructor    = Instructor.find_by(instructor_id: instructor_id)
      next unless instructor
      colour = colours[idx % colours.length]; idx += 1
      days   = (config[:days] || config['days'] || []).map(&:to_i)
      times  = config[:times] || config['times'] || []
      type   = config[:class_type] || config['class_type'] || 'car'
      days.each do |d|
        slot_date = week_start + (d - 1).days
        times.each do |t|
          next if Schedule.find_by(instructor_id: instructor_id, schedule_date: slot_date, time_slot: t)
          attrs2 = { instructor_id: instructor_id, schedule_date: slot_date,
                    time_slot: t, class_type: type, is_available: true }
          attrs2[:colour] = colour if Schedule.column_names.include?('colour')
          Schedule.create!(attrs2)
          created += 1
        end
      end
    end
    render json: { success: true, created: created, message: "Generated #{created} slots" }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  # DELETE /api/schedules/week
  def clear_week
    week_start = Date.parse(params[:week_start])
    week_end   = week_start + 6.days
    confirmed  = Booking.where(status: 'confirmed').pluck(:schedule_id).compact
    safe       = Schedule.where(schedule_date: week_start..week_end).where.not(schedule_id: confirmed)
    count      = safe.count
    safe.destroy_all
    render json: { success: true, deleted: count, message: "Cleared #{count} slots" }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  # PUT /api/schedules/:id
  def update
    schedule = Schedule.find(params[:id])
    schedule.update!(
      is_available: params[:is_available].nil? ? schedule.is_available : params[:is_available],
      class_type:   params[:class_type] || schedule.class_type,
      colour:       params[:colour]     || schedule.colour
    )
    render json: { success: true, schedule: format_schedule(schedule) }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  private

  # Silently generates slots for a date range using fixed school rules
  # Called automatically — student never sees this happening
  def auto_generate_slots(from_date, to_date)
    instructors = Instructor.all.order(:instructor_id)
    return if instructors.empty?

    colours = %w[teal amber blue green purple]

    instructors.each_with_index do |instructor, idx|
      colour  = colours[idx % colours.length]
      current = from_date

      while current <= to_date
        # WORKING_DAYS: 0=Sun,1=Mon,2=Tue,4=Thu,6=Sat
        day_num = current.wday
        if WORKING_DAYS.include?(day_num)
          WORKING_SLOTS.each do |time_str|
            # Skip if already exists
            next if Schedule.exists?(
              instructor_id: instructor.instructor_id,
              schedule_date: current,
              time_slot:     time_str
            )
            attrs = {
              instructor_id: instructor.instructor_id,
              schedule_date: current,
              time_slot:     time_str,
              class_type:    'car',
              is_available:  true
            }
            attrs[:colour] = colour if Schedule.column_names.include?('colour')
            Schedule.create!(attrs)
          end
        end
        current += 1.day
      end
    end
  rescue => e
    Rails.logger.error "Auto-generate slots failed: #{e.message}"
    # Silent fail — don't crash the calendar request
  end

  def format_schedule(s)
    {
      schedule_id:   s.schedule_id || s.id,
      date:          s.schedule_date,
      time:          s.time_slot,
      start_time:    s.time_slot,
      instructor:    s.try(:instructor_name) || s.try(:instructor)&.name || 'Unknown',
      instructor_id: s.instructor_id,
      class_type:    s.class_type,
      is_available:  s.is_available,
      colour:        s.try(:colour) || 'teal'
    }
  end
end