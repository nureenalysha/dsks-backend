# app/mailers/student_mailer.rb
require 'resend'

class StudentMailer
  def self.setup
    Resend.api_key = ENV['RESEND_API_KEY']
  end

  # ── Email 1: Booking Confirmation ──────────────────────────
  def self.booking_confirmation(booking)
    setup

    student_name  = booking[:student_name]  || 'Student'
    student_email = booking[:student_email] || ''
    date          = booking[:schedule_date] ? Date.parse(booking[:schedule_date].to_s).strftime('%A, %-d %B %Y') : '--'
    time          = format_time(booking[:time_slot])
    instructor    = booking[:instructor_name] || '--'
    class_type    = booking[:class_type] == 'commercial' ? 'DA — Car Automatic' : 'D — Car Manual'
    first_name    = student_name.split(' ').first

    html_body = <<~HTML
      <!DOCTYPE html>
      <html>
      <head>
        <meta charset="UTF-8"/>
        <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
      </head>
      <body style="margin:0;padding:0;background:#f1f5f9;font-family:'Helvetica Neue',Arial,sans-serif;">
        <div style="max-width:560px;margin:32px auto;background:white;border-radius:16px;
                    overflow:hidden;box-shadow:0 4px 24px rgba(0,0,0,0.08);">

          <!-- Header -->
          <div style="background:#1E293B;padding:28px 32px;">
            <div style="font-size:22px;font-weight:700;color:white;letter-spacing:-0.02em;">
              DSKS Imkeda
            </div>
            <div style="font-size:12px;color:#94a3b8;margin-top:4px;">
              Imkeda Driving School Keramat
            </div>
          </div>

          <!-- Green banner -->
          <div style="background:#10b981;padding:16px 32px;display:flex;align-items:center;gap:10px;">
            <div style="width:24px;height:24px;border-radius:50%;background:white;
                        display:flex;align-items:center;justify-content:center;
                        font-size:14px;font-weight:700;color:#10b981;flex-shrink:0;">✓</div>
            <div style="font-size:14px;font-weight:600;color:white;">
              Booking Confirmed!
            </div>
          </div>

          <!-- Body -->
          <div style="padding:32px;">
            <p style="font-size:15px;color:#1e293b;margin:0 0 20px;">
              Hi <strong>#{first_name}</strong>,
            </p>
            <p style="font-size:14px;color:#475569;line-height:1.6;margin:0 0 24px;">
              Your driving class has been successfully confirmed. Here are your booking details:
            </p>

            <!-- Booking Details Card -->
            <div style="background:#f8fafc;border:1px solid #e2e8f0;border-radius:12px;
                        padding:20px;margin-bottom:24px;">
              <table style="width:100%;border-collapse:collapse;">
                <tr>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Date</span>
                  </td>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{date}</span>
                  </td>
                </tr>
                <tr>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Time</span>
                  </td>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{time}</span>
                  </td>
                </tr>
                <tr>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Instructor</span>
                  </td>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{instructor}</span>
                  </td>
                </tr>
                <tr>
                  <td style="padding:8px 0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Class Type</span>
                  </td>
                  <td style="padding:8px 0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{class_type}</span>
                  </td>
                </tr>
              </table>
            </div>

            <!-- Reminder -->
            <div style="background:#eff6ff;border:1px solid #bfdbfe;border-radius:10px;
                        padding:14px 16px;margin-bottom:24px;">
              <p style="font-size:13px;color:#1e40af;margin:0;line-height:1.6;">
                📋 Please remember to bring your <strong>L License (LDL)</strong> and
                <strong>IC (Identity Card)</strong> and
                arrive <strong>10 minutes early</strong>.
              </p>
            </div>

            <!-- CTA Button -->
            <div style="text-align:center;margin-bottom:24px;">
              <a href="#{ENV['FRONTEND_URL'] || 'https://dsks-frontend.onrender.com'}"
                 style="display:inline-block;background:#1E293B;color:white;
                        padding:12px 28px;border-radius:10px;font-size:14px;
                        font-weight:600;text-decoration:none;">
                View My Schedule →
              </a>
            </div>

            <p style="font-size:12px;color:#94a3b8;text-align:center;margin:0;">
              If you need to cancel, please login to the system and cancel
              at least 24 hours before your class.
            </p>
          </div>

          <!-- Footer -->
          <div style="background:#f8fafc;border-top:1px solid #e2e8f0;
                      padding:16px 32px;text-align:center;">
            <p style="font-size:11px;color:#94a3b8;margin:0;">
              DSKS Imkeda Driving School Keramat &middot; Est. 1988
            </p>
          </div>
        </div>
      </body>
      </html>
    HTML

    return unless student_email.include?('@')

    Resend::Emails.send({
      from:    'DSKS Imkeda <onboarding@resend.dev>',
      to:      [student_email],
      subject: "✅ Booking Confirmed — #{date} at #{time}",
      html:    html_body
    })

  rescue => e
    Rails.logger.error "BookingConfirmation email error: #{e.message}"
  end

  # ── Email 2: Class Reminder ─────────────────────────────────
  def self.class_reminder(booking)
    setup

    student_name  = booking[:student_name]  || 'Student'
    student_email = booking[:student_email] || ''
    date          = booking[:schedule_date] ? Date.parse(booking[:schedule_date].to_s).strftime('%A, %-d %B %Y') : '--'
    time          = format_time(booking[:time_slot])
    instructor    = booking[:instructor_name] || '--'
    days_until    = booking[:days_until] || 3
    first_name    = student_name.split(' ').first

    html_body = <<~HTML
      <!DOCTYPE html>
      <html>
      <head>
        <meta charset="UTF-8"/>
        <meta name="viewport" content="width=device-width, initial-scale=1.0"/>
      </head>
      <body style="margin:0;padding:0;background:#f1f5f9;font-family:'Helvetica Neue',Arial,sans-serif;">
        <div style="max-width:560px;margin:32px auto;background:white;border-radius:16px;
                    overflow:hidden;box-shadow:0 4px 24px rgba(0,0,0,0.08);">

          <!-- Header -->
          <div style="background:#1E293B;padding:28px 32px;">
            <div style="font-size:22px;font-weight:700;color:white;letter-spacing:-0.02em;">
              DSKS Imkeda
            </div>
            <div style="font-size:12px;color:#94a3b8;margin-top:4px;">
              Imkeda Driving School Keramat
            </div>
          </div>

          <!-- Amber banner -->
          <div style="background:#f59e0b;padding:16px 32px;">
            <div style="font-size:14px;font-weight:600;color:white;">
              🔔 Reminder: Your class is in #{days_until} day#{days_until == 1 ? '' : 's'}!
            </div>
          </div>

          <!-- Body -->
          <div style="padding:32px;">
            <p style="font-size:15px;color:#1e293b;margin:0 0 20px;">
              Hi <strong>#{first_name}</strong>,
            </p>
            <p style="font-size:14px;color:#475569;line-height:1.6;margin:0 0 24px;">
              Just a friendly reminder that you have a driving class coming up soon!
            </p>

            <!-- Booking Details Card -->
            <div style="background:#f8fafc;border:1px solid #e2e8f0;border-radius:12px;
                        padding:20px;margin-bottom:24px;">
              <table style="width:100%;border-collapse:collapse;">
                <tr>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Date</span>
                  </td>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{date}</span>
                  </td>
                </tr>
                <tr>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Time</span>
                  </td>
                  <td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{time}</span>
                  </td>
                </tr>
                <tr>
                  <td style="padding:8px 0;">
                    <span style="font-size:11px;font-weight:600;color:#94a3b8;
                                 text-transform:uppercase;letter-spacing:0.06em;">Instructor</span>
                  </td>
                  <td style="padding:8px 0;text-align:right;">
                    <span style="font-size:13px;font-weight:600;color:#1e293b;">#{instructor}</span>
                  </td>
                </tr>
              </table>
            </div>

            <!-- Checklist -->
            <div style="background:#f0fdf4;border:1px solid #bbf7d0;border-radius:10px;
                        padding:14px 16px;margin-bottom:24px;">
              <p style="font-size:13px;font-weight:600;color:#166534;margin:0 0 8px;">
                Before your class, make sure you have:
              </p>
              <p style="font-size:13px;color:#15803d;margin:0;line-height:1.8;">
                ✅ L License (LDL) — valid and not expired<br/>
                ✅ IC (Identity Card)<br/>
                ✅ Comfortable clothing and closed shoes<br/>
                ✅ Arrive 10 minutes early
              </p>
            </div>

            <!-- CTA -->
            <div style="text-align:center;margin-bottom:24px;">
              <a href="#{ENV['FRONTEND_URL'] || 'https://dsks-frontend.onrender.com'}"
                 style="display:inline-block;background:#1E293B;color:white;
                        padding:12px 28px;border-radius:10px;font-size:14px;
                        font-weight:600;text-decoration:none;">
                View My Schedule →
              </a>
            </div>

            <p style="font-size:12px;color:#94a3b8;text-align:center;margin:0;">
              Need to cancel? Please login and cancel at least 24 hours before your class.
            </p>
          </div>

          <!-- Footer -->
          <div style="background:#f8fafc;border-top:1px solid #e2e8f0;
                      padding:16px 32px;text-align:center;">
            <p style="font-size:11px;color:#94a3b8;margin:0;">
              DSKS Imkeda Driving School Keramat &middot; Est. 1988
            </p>
          </div>
        </div>
      </body>
      </html>
    HTML

    return unless student_email.include?('@')

    Resend::Emails.send({
      from:    'DSKS Imkeda <onboarding@resend.dev>',
      to:      [student_email],
      subject: "🔔 Reminder: Your Driving Class is in #{days_until} Day#{days_until == 1 ? '' : 's'} — #{date}",
      html:    html_body
    })

  rescue => e
    Rails.logger.error "ClassReminder email error: #{e.message}"
  end

  # ── Private Helpers ──────────────────────────────────────────
  def self.format_time(raw)
    return '--' unless raw
    map = {
      '09:00' => '9:00 AM – 11:00 AM',
      '11:00' => '11:00 AM – 1:00 PM',
      '14:00' => '2:00 PM – 4:00 PM'
    }
    t = raw.to_s.include?('T') ?
      raw.to_s.match(/T(\d{2}:\d{2})/i)&.captures&.first :
      raw.to_s[0,5]
    map[t] || t || '--'
  end
end