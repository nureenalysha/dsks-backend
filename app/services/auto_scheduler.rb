# app/services/auto_scheduler.rb
# ============================================================
# DSKS — Progress-Based Intelligent Scheduling Engine
# Stage-aware: KPP02 / KPP03 demand matching + XAI
# ============================================================

class AutoScheduler

  # Malaysian driving school hours by license type
  # Cars only (D=car, DA=commercial)
  KPP02_TOTALS = { 'car' => 5.5, 'commercial' => 5.5 }
  KPP03_TOTALS = { 'car' => 10.0, 'commercial' => 10.0 }
  KPP02_TOTAL  = 5.5
  KPP03_TOTAL  = 10.0
  SESSION_HOURS = 2.0

  def self.kpp02_total(license)
    KPP02_TOTALS[license.to_s] || 5.5
  end

  def self.kpp03_total(license)
    KPP03_TOTALS[license.to_s] || 10
  end

  # ── Determine which stage a student is at ───────────────
  def self.student_stage(progress)
    return :licensed    if progress&.jpj_exam_passed
    return :qti         if progress&.qti_test_passed
    return :kpp03       if progress&.ldl_obtained &&
                           progress.kpp02_hours_completed.to_f >= KPP02_TOTAL.to_f &&
                           KPP02_TOTAL.to_f > 0
    return :kpp02       if progress&.ldl_obtained
    return :pre_ldl     if progress&.computer_test_passed
    return :pre_computer if progress&.theory_class_attended
    return :pre_theory  # has not started anything yet
  end

  # ── Calculate priority score ─────────────────────────────
  # Only called for students who HAVE LDL (kpp02/kpp03 stage)
  # Score is based on URGENCY:
  #   1. LDL expiry — most urgent
  #   2. KPP hours remaining — how far behind
  #   3. Last booking date — how long since last class
  def self.calculate_score(student, progress)
    score   = 0
    reasons = []

    return { score: 0, reasons: ['Student has obtained license'], priority: 'licensed', stage: :licensed } if progress&.jpj_exam_passed

    stage = student_stage(progress)

    # ── URGENCY 1: LDL Expiry (highest priority) ──────────
    # Student has valid LDL (expired ones already excluded)
    # Score based on how soon LDL expires
    if progress&.ldl_expiry_date
      days_left = ((progress.ldl_expiry_date.to_date - Date.today) rescue nil)
      if days_left
        if days_left <= 14
          score += 9; reasons << "LDL expires in #{days_left.to_i} days — very urgent, must complete hours"
        elsif days_left <= 30
          score += 7; reasons << "LDL expires in #{days_left.to_i} days — urgent"
        elsif days_left <= 60
          score += 4; reasons << "LDL expires in #{days_left.to_i} days"
        end
      end
    end

    # ── URGENCY 2: KPP Hours Remaining ────────────────────
    # More hours remaining = more urgent to book
    if progress
      if stage == :kpp02
        kpp02_total = kpp02_total(student.license_type)
        remaining   = kpp02_total - progress.kpp02_hours_completed.to_f
        pct_done    = (progress.kpp02_hours_completed.to_f / kpp02_total * 100).round

        if pct_done == 0
          score += 8; reasons << "KPP02 Circuit not started — 0/#{kpp02_total} hours"
        elsif pct_done < 50
          score += 5; reasons << "KPP02 Circuit #{pct_done}% done — #{remaining.round(1)} hours remaining"
        elsif pct_done < 100
          score += 2; reasons << "KPP02 Circuit almost done — #{remaining.round(1)} hours remaining"
        end
      end

      if stage == :kpp03
        kpp03_total = kpp03_total(student.license_type)
        remaining   = kpp03_total - progress.kpp03_hours_completed.to_f
        pct_done    = (progress.kpp03_hours_completed.to_f / kpp03_total * 100).round

        if pct_done == 0
          score += 8; reasons << "KPP03 Road not started — 0/#{kpp03_total} hours"
        elsif pct_done < 50
          score += 5; reasons << "KPP03 Road #{pct_done}% done — #{remaining.round(1)} hours remaining"
        elsif pct_done < 100
          score += 2; reasons << "KPP03 Road almost done — #{remaining.round(1)} hours remaining"
        end
      end
    end

    # ── URGENCY 3: Last Booking Date ──────────────────────
    # How long since student last had a class
    last_booking = Booking
      .where(student_id: student.student_id, status: 'confirmed')
      .order(created_at: :desc).first

    if last_booking.nil?
      score += 5; reasons << 'Has not booked any class yet'
    else
      days = ((Time.now - last_booking.created_at) / 86400).round
      if days >= 30
        score += 4; reasons << "No class for #{days} days"
      elsif days >= 14
        score += 2; reasons << "No class for #{days} days"
      end
    end

    priority = score >= 12 ? 'high' : score >= 6 ? 'medium' : 'low'
    { score: score, reasons: reasons, priority: priority, stage: stage }
  end

  # ── Analyse demand: how many KPP02 vs KPP03 students ────
  def self.analyse_demand(students)
    demand = { pre_theory: 0, pre_computer: 0, pre_ldl: 0, kpp02: 0, kpp03: 0, qti: 0, licensed: 0 }
    students.each do |s|
      progress = Progress.find_by(student_id: s.student_id)
      stage    = student_stage(progress)
      demand[stage] = (demand[stage] || 0) + 1
    end
    demand
  end

  # ── MAIN RUN ─────────────────────────────────────────────
  def self.run(week_start: Date.today.beginning_of_week(:monday))
    week_end = week_start + 6.days

    all_slots = Schedule.where(schedule_date: week_start..week_end)
                        .order(:schedule_date, :time_slot)

    return { success: false, error: 'No available slots. Generate schedule first.' } if all_slots.empty?

    # Students not yet booked this week
    booked_ids   = Booking.where(schedule_id: all_slots.map(&:schedule_id), status: 'confirmed').pluck(:student_id)
    students     = Student.all.reject { |s| booked_ids.include?(s.student_id) }

    # Analyse demand
    demand = analyse_demand(students)

    # Only suggest for students who:
    # 1. Have LDL obtained
    # 2. Are at kpp02 or kpp03 stage (not licensed, not pre-LDL)
    # 3. Have no upcoming confirmed bookings this week
    upcoming_bookings = Booking
      .joins(:schedule)
      .where(status: 'confirmed')
      .where('schedules.schedule_date >= ?', Date.today)
      .pluck(:student_id)

    scored = students.map do |s|
      progress   = Progress.find_by(student_id: s.student_id)
      score_data = calculate_score(s, progress)
      { student: s, progress: progress }.merge(score_data)
    end
    .reject { |s| s[:stage] == :licensed }
    .reject { |s| [:pre_theory, :pre_computer, :pre_ldl, :qti].include?(s[:stage]) }
    .reject { |s|
      # Exclude students who CANNOT book due to expired licenses
      progress = s[:progress]
      today    = Date.today

      # Reject if LDL expired
      ldl_expired  = progress&.ldl_expiry_date &&
                     (progress.ldl_expiry_date.to_date < today rescue false)

      # Reject if computer test expired
      comp_expired = progress&.computer_test_expiry &&
                     (progress.computer_test_expiry.to_date < today rescue false)

      ldl_expired || comp_expired
    }
    .reject { |s|
      # Skip if student already has a confirmed future booking
      upcoming_bookings.include?(s[:student].student_id)
    }
    .sort_by { |s| -s[:score] }

    assigned      = []
    waitlisted    = []
    slot_usage = Hash.new(0)  # count suggestions per slot (max 3)

    scored.each do |item|
      slot = find_best_slot(item, all_slots, slot_usage)

      if slot
        instr = Instructor.find_by(instructor_id: slot.instructor_id)
        slot_usage[slot.schedule_id] += 1

        assigned << {
          student_id:   item[:student].student_id,
          student_name: item[:student].student_profile&.name || 'Unknown',
          phone:        item[:student].student_profile&.phone || '',
          score:        item[:score],
          priority:     item[:priority],
          stage:        item[:stage].to_s,
          reasons:      item[:reasons],
          slot_date:    slot.schedule_date,
          slot_time:    format_time(slot.time_slot),
          slot_type:    slot.class_type,
          instructor:   instr&.name || 'Unknown',
          schedule_id:  slot.schedule_id,
          explanation:  build_explanation(item, slot, instr)
        }
      else
        waitlisted << {
          student_id:     item[:student].student_id,
          student_name:   item[:student].student_profile&.name || 'Unknown',
          score:          item[:score],
          priority:       item[:priority],
          stage:          item[:stage].to_s,
          reasons:        item[:reasons],
          reason_no_slot: 'No available slot this week'
        }
      end
    end

    {
      success:    true,
      assigned:   assigned,
      waitlisted: waitlisted,
      demand:     demand,
      summary: {
        total_students:   scored.length,
        total_assigned:   assigned.length,
        total_waitlisted: waitlisted.length,
        kpp02_demand:     demand[:kpp02],
        kpp03_demand:     demand[:kpp03],
        slots_remaining:  all_slots.length - slot_usage.length
      }
    }
  end

  # ── Find best slot for student based on their stage ──────
  def self.find_best_slot(item, all_slots, slot_usage)
    stage        = item[:stage]
    license_type = item[:student].license_type || 'car'

    # Find available slots not already used
    # Accept car slots for car/commercial students
    matching = all_slots.select do |s|
      (slot_usage[s.schedule_id] || 0) < 3 &&
      s.is_available &&
      slot_matches_stage?(s, stage)
    end

    return nil if matching.empty?

    # Check slot capacity — max 3 bookings per slot
    matching = matching.select do |s|
      booked_count = Booking.where(schedule_id: s.schedule_id, status: 'confirmed').count
      booked_count < 3
    end

    return nil if matching.empty?

    # Sort by: earliest date → earliest time
    matching.sort_by { |s| [s.schedule_date, s.time_slot.to_s] }.first
  end

  # ── Does this slot match the student's current stage ─────
  def self.slot_matches_stage?(slot, stage)
    # Slots are just 'car' or 'commercial' type
    # KPP02 and KPP03 both use the same car slots
    # So any available car/commercial slot works for any stage
    true
  end

  # ── Fill empty slots ─────────────────────────────────────
  def self.fill_empty_slots(week_start: Date.today.beginning_of_week(:monday))
    week_end   = week_start + 6.days
    empty      = Schedule.where(schedule_date: week_start..week_end).where(is_available: true)
    return { success: true, filled: 0, message: 'No empty slots' } if empty.empty?

    waitlisted = get_waitlisted_students(week_start, week_end)
    return { success: true, filled: 0, message: 'No students on waitlist' } if waitlisted.empty?

    filled  = 0
    used    = []
    results = []

    waitlisted.each do |item|
      slot = find_best_slot(item, empty, used)
      next unless slot

      # Suggestion only — no booking created
      used << slot.schedule_id
      filled += 1

      results << {
        student_id:   item[:student].student_id,
        student_name: item[:student].student_profile&.name || 'Unknown',
        score:        item[:score],
        slot_date:    slot.schedule_date,
        slot_time:    format_time(slot.time_slot),
        schedule_id:  slot.schedule_id,
        instructor:   Instructor.find_by(instructor_id: slot.instructor_id)&.name || 'Unknown',
        explanation:  build_explanation(item, slot, nil)
      }
    end

    { success: true, filled: filled, results: results }
  end

  # ── Get waitlisted students ──────────────────────────────
  def self.get_waitlisted_students(week_start, week_end)
    booked_ids = Booking.where(status: 'confirmed').pluck(:student_id).uniq
    Student.includes(:student_profile).where.not(student_id: booked_ids)
      .map { |s|
        progress   = Progress.find_by(student_id: s.student_id)
        score_data = calculate_score(s, progress)
        { student: s, progress: progress }.merge(score_data)
      }
      .reject { |s| s[:stage] == :licensed }
      .sort_by { |s| -s[:score] }
  end

  # ── Demand analysis for admin dashboard ─────────────────
  def self.dashboard_stats(week_start: Date.today.beginning_of_week(:monday))
    week_end   = week_start + 6.days
    all_slots  = Schedule.where(schedule_date: week_start..week_end)
    students   = Student.all
    demand     = analyse_demand(students)

    booked     = Booking.where(schedule_id: all_slots.map(&:schedule_id))
    confirmed  = booked.where(status: 'confirmed').count
    empty      = all_slots.where(is_available: true).count

    instr_util = Schedule.where(schedule_date: week_start..week_end)
                         .joins(:instructor)
                         .group('instructors.name')
                         .select('instructors.name, COUNT(*) as total_slots,
                                  SUM(CASE WHEN is_available = false THEN 1 ELSE 0 END) as used_slots')

    {
      demand:        demand,
      slots_total:   all_slots.count,
      slots_empty:   empty,
      slots_filled:  all_slots.count - empty,
      confirmed:     confirmed,
      instructor_utilisation: instr_util.map { |i|
        {
          name:       i.name,
          total:      i.total_slots.to_i,
          used:       i.used_slots.to_i,
          pct:        i.total_slots.to_i > 0 ? ((i.used_slots.to_f / i.total_slots.to_f) * 100).round : 0
        }
      }
    }
  end

  private

  def self.count_completed_steps(p)
    [p.theory_class_attended, p.computer_test_passed, p.ldl_obtained,
     (p.kpp02_hours_completed.to_f >= KPP02_TOTAL.to_f && KPP02_TOTAL.to_f > 0),
     (p.kpp03_hours_completed.to_f >= KPP03_TOTAL.to_f && KPP03_TOTAL.to_f > 0),
     p.qti_test_passed, p.jpj_exam_passed].count(true)
  end

  def self.build_note(item)
    "Auto-scheduled. Stage: #{item[:stage].to_s.upcase}. Score: #{item[:score]}. #{item[:reasons].first(2).join('; ')}"
  end

  def self.build_explanation(item, slot, instr)
    stage_label = {
      pre_theory:   'Pre-Theory',
      pre_computer: 'Pre-Computer Test',
      pre_ldl:      'Pre-LDL',
      kpp02:        'KPP02 Circuit',
      kpp03:        'KPP03 Road',
      qti:          'QTI Test',
      licensed:     'Licensed'
    }[item[:stage]] || item[:stage].to_s
    date_str    = slot.schedule_date.strftime('%a, %d %b')
    time_str    = format_time(slot.time_slot)
    reasons_str = item[:reasons].first(2).map(&:downcase).join(' and ')
    "Assigned #{stage_label} slot on #{date_str} at #{time_str} because: #{reasons_str}"
  end

  def self.format_time(raw)
    return '--' unless raw
    s = raw.to_s.strip
    map = { '09:00' => '9:00 AM', '11:00' => '11:00 AM', '14:00' => '2:00 PM' }

    hhmm = if s =~ /[T ](\d{2}:\d{2}):\d{2}/    then $1
             elsif s =~ /^(\d{2}:\d{2}):\d{2}/   then $1
             elsif s =~ /^(\d{2}:\d{2})$/         then s
             elsif s =~ /(\d{2}):(\d{2})/         then "#{$1}:#{$2}"
             else s[0,5]
             end

    map[hhmm] || hhmm || '--'
  end
end