class Api::ProgressController < ApplicationController
  skip_before_action :verify_authenticity_token

  # Cars only
  KPP02_TOTAL   = 5.5
  KPP03_TOTAL   = 10.0
  SESSION_HOURS = 2.0  # each confirmed booking = 2 hours

  # GET /api/progress
  def index
    progress_list = Progress.joins(:student)
                            .joins('LEFT JOIN student_profile ON student_profile.student_id = students.student_id')
                            .order('students.student_id')
                            .select('progress.*, students.license_type, student_profile.name')

    render json: progress_list.map { |p| format_progress(p) }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # GET /api/progress/:id
  def show
    p = Progress.joins(:student)
                .joins('LEFT JOIN student_profile ON student_profile.student_id = students.student_id')
                .where('progress.student_id = ?', params[:id])
                .select('progress.*, students.license_type, student_profile.name')
                .first
    return render json: { error: 'Not found' }, status: :not_found unless p
    render json: format_progress(p)
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # PUT /api/progress/:id
  def update
    p = Progress.find_by(student_id: params[:id])
    return render json: { error: 'Not found' }, status: :not_found unless p

    # Store old values before update
    old_ldl_expiry  = p.ldl_expiry_date&.to_s
    old_comp_expiry = p.computer_test_expiry&.to_s

    # Only allow manual fields — KPP hours are auto-calculated
    allowed = %w[
      theory_class_attended computer_test_passed
      computer_test_date computer_test_expiry
      ldl_obtained ldl_issue_date ldl_expiry_date
      qti_test_passed jpj_exam_passed notes
    ]
    p.update!(params.permit(*allowed).to_h)

    # Auto-sync license_history if dates changed
    sync_license_history(p, old_ldl_expiry, old_comp_expiry, params)

    # Auto-cancel future bookings if LDL or computer test expired
    auto_cancel_if_expired(p)

    render json: { success: true, progress: format_progress(p) }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  private

  def sync_license_history(progress, old_ldl_expiry, old_comp_expiry, params)
    student_id = progress.student_id

    # Sync LDL — if expiry date changed and new dates provided
    new_ldl_expiry = params[:ldl_expiry_date]
    if new_ldl_expiry.present? && new_ldl_expiry != old_ldl_expiry
      # Mark existing active LDL records as expired
      LicenseHistory
        .where(student_id: student_id, type: 'ldl', status: 'active')
        .where.not(expiry_date: new_ldl_expiry)
        .update_all(status: 'expired')

      # Create new active record if not already exists
      unless LicenseHistory.exists?(
        student_id:  student_id,
        type:        'ldl',
        expiry_date: new_ldl_expiry,
        status:      'active'
      )
        LicenseHistory.create!(
          student_id:  student_id,
          type:        'ldl',
          issue_date:  params[:ldl_issue_date],
          expiry_date: new_ldl_expiry,
          status:      'active'
        )
      end
    end

    # Sync Computer Test — if expiry date changed
    new_comp_expiry = params[:computer_test_expiry]
    if new_comp_expiry.present? && new_comp_expiry != old_comp_expiry
      # Mark existing active computer test records as expired
      LicenseHistory
        .where(student_id: student_id, type: 'computer_test', status: 'active')
        .where.not(expiry_date: new_comp_expiry)
        .update_all(status: 'expired')

      # Create new active record if not already exists
      unless LicenseHistory.exists?(
        student_id:  student_id,
        type:        'computer_test',
        expiry_date: new_comp_expiry,
        status:      'active'
      )
        LicenseHistory.create!(
          student_id:  student_id,
          type:        'computer_test',
          issue_date:  params[:computer_test_date],
          expiry_date: new_comp_expiry,
          status:      'active'
        )
      end
    end
  rescue => e
    Rails.logger.warn "sync_license_history error: #{e.message}"
  end

  def auto_cancel_if_expired(progress)
    today   = Date.today
    expired = false
    reason  = ''
    full_restart = false

    # Check computer test expiry — if exceeded 2 years → full restart
    if progress.computer_test_expiry && progress.computer_test_expiry.to_date < today
      years_expired = (today - progress.computer_test_expiry.to_date).to_f / 365
      expired = true
      reason  = 'Computer test expired'

      if years_expired >= 0
        # Computer test expired = full restart required
        full_restart = true
      end
    end

    # Check LDL expiry (no full restart — just block booking)
    if progress.ldl_expiry_date && progress.ldl_expiry_date.to_date < today
      expired = true
      reason  = reason.empty? ? 'LDL expired' : "#{reason} and LDL expired"
    end

    return unless expired

    if full_restart
      # Full restart — reset ALL progress fields
      progress.update(
        theory_class_attended: false,
        computer_test_passed:  false,
        computer_test_date:    nil,
        computer_test_expiry:  nil,
        ldl_obtained:          false,
        ldl_issue_date:        nil,
        ldl_expiry_date:       nil,
        qti_test_passed:       false,
        jpj_exam_passed:       false
      )
      Rails.logger.info "Full restart for student #{progress.student_id} — computer test exceeded 2 years"
    end

    # Cancel all future confirmed bookings
    future_bookings = Booking
      .joins(:schedule)
      .where(student_id: progress.student_id, status: 'confirmed')
      .where('schedules.schedule_date > ?', today)

    future_bookings.each do |b|
      b.update(status: 'cancelled')
      Schedule.find_by(schedule_id: b.schedule_id)&.update(is_available: true)
    end

    Rails.logger.info "Auto-cancelled #{future_bookings.count} bookings for student #{progress.student_id} — #{reason}"
  end

  def calculate_kpp_hours(student_id, ldl_obtained)
    return { kpp02: 0.0, kpp03: 0.0 } unless ldl_obtained

    # Get all past confirmed bookings (date <= today)
    today = Date.today
    past_bookings = Booking
      .joins(:schedule)
      .where(student_id: student_id, status: 'confirmed')
      .where('schedules.schedule_date <= ?', today)
      .order('schedules.schedule_date ASC, schedules.time_slot ASC')

    kpp02_hours = 0.0
    kpp03_hours = 0.0

    past_bookings.each do |b|
      if kpp02_hours < KPP02_TOTAL
        # Still filling KPP02
        remaining = KPP02_TOTAL - kpp02_hours
        add = [SESSION_HOURS, remaining].min
        kpp02_hours += add
      else
        # KPP02 complete — count towards KPP03
        kpp03_hours += SESSION_HOURS
      end
    end

    { kpp02: kpp02_hours.round(1), kpp03: kpp03_hours.round(1) }
  end

  def format_progress(p)
    # Auto-calculate KPP hours from bookings
    kpp_hours = calculate_kpp_hours(p.student_id, p.ldl_obtained)

    {
      progress_id:           p.progress_id,
      student_id:            p.student_id,
      name:                  p.try(:name) || 'Unknown',
      license_type:          p.try(:license_type) || 'car',
      theory_class_attended: p.theory_class_attended,
      computer_test_passed:  p.computer_test_passed,
      computer_test_date:    p.computer_test_date,
      computer_test_expiry:  p.computer_test_expiry,
      ldl_obtained:          p.ldl_obtained,
      ldl_issue_date:        p.try(:ldl_issue_date),
      ldl_expiry_date:       p.ldl_expiry_date,
      kpp02_hours_completed: kpp_hours[:kpp02],
      kpp02_total:           KPP02_TOTAL,
      kpp03_hours_completed: kpp_hours[:kpp03],
      kpp03_total:           KPP03_TOTAL,
      qti_test_passed:       p.qti_test_passed,
      jpj_exam_passed:       p.jpj_exam_passed,
      notes:                 p.try(:notes)
    }
  end
end