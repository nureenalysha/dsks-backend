class Api::LicenseHistoryController < ApplicationController
  skip_before_action :verify_authenticity_token

  # GET /api/students/:id/license_history
  def index
    history = LicenseHistory
      .where(student_id: params[:id])
      .order(created_at: :desc)
    render json: history.map { |h| format_history(h) }
  rescue => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # POST /api/students/:id/license_history
  def create
    student_id = params[:id]
    type       = params[:type]  # 'ldl' or 'computer_test'

    # Mark all existing active records of same type as expired
    LicenseHistory
      .where(student_id: student_id, type: type, status: 'active')
      .update_all(status: 'expired')

    # Create new active record
    record = LicenseHistory.create!(
      student_id:  student_id,
      type:        type,
      issue_date:  params[:issue_date],
      expiry_date: params[:expiry_date],
      status:      'active',
      notes:       params[:notes]
    )

    # Also update progress table for backward compatibility
    progress = Progress.find_by(student_id: student_id)
    if progress
      if type == 'ldl'
        progress.update(
          ldl_obtained:    true,
          ldl_issue_date:  params[:issue_date],
          ldl_expiry_date: params[:expiry_date]
        )
      elsif type == 'computer_test'
        progress.update(
          computer_test_passed:  true,
          computer_test_date:    params[:issue_date],
          computer_test_expiry:  params[:expiry_date]
        )
      end
    end

    render json: { success: true, record: format_history(record) }
  rescue => e
    render json: { success: false, errors: [e.message] }, status: :unprocessable_entity
  end

  private

  def format_history(h)
    {
      id:          h.id,
      student_id:  h.student_id,
      type:        h.type,
      issue_date:  h.issue_date&.to_s,
      expiry_date: h.expiry_date&.to_s,
      status:      h.status,
      notes:       h.notes,
      created_at:  h.created_at
    }
  end
end