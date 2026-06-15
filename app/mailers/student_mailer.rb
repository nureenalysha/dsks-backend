# app/mailers/student_mailer.rb
require 'net/http'
require 'json'

class StudentMailer
  SENDGRID_API_KEY = ENV['SENDGRID_API_KEY']
  FROM_EMAIL       = 'sekolahmemandukeramat@gmail.com'
  FROM_NAME        = 'DSKS Imkeda Driving School'

  # ── Email 1: Booking Confirmation ──────────────────────────
  def self.booking_confirmation(booking)
    student_name   = booking[:student_name]  || 'Student'
    student_email  = booking[:student_email] || ''
    date           = booking[:schedule_date] ? Date.parse(booking[:schedule_date].to_s).strftime('%A, %-d %B %Y') : '--'
    time           = format_time(booking[:time_slot])
    instructor     = booking[:instructor_name] || '--'
    class_type     = booking[:class_type] == 'commercial' ? 'DA — Car Automatic' : 'D — Car Manual'
    first_name     = student_name.split(' ').first
    frontend_url   = ENV['FRONTEND_URL'] || 'https://dsks-frontend.onrender.com'

    return unless student_email.include?('@')

    subject = "✅ Booking Confirmed — #{date} at #{time}"
    html    = booking_confirmation_html(first_name, date, time, instructor, class_type, frontend_url)

    send_email(to: student_email, subject: subject, html: html)

  rescue => e
    Rails.logger.error "BookingConfirmation email error: #{e.message}"
  end

  # ── Email 2: Class Reminder ─────────────────────────────────
  def self.class_reminder(booking)
    student_name   = booking[:student_name]  || 'Student'
    student_email  = booking[:student_email] || ''
    date           = booking[:schedule_date] ? Date.parse(booking[:schedule_date].to_s).strftime('%A, %-d %B %Y') : '--'
    time           = format_time(booking[:time_slot])
    instructor     = booking[:instructor_name] || '--'
    days_until     = booking[:days_until] || 3
    first_name     = student_name.split(' ').first
    frontend_url   = ENV['FRONTEND_URL'] || 'https://dsks-frontend.onrender.com'

    return unless student_email.include?('@')

    subject = "🔔 Reminder: Your Driving Class is in #{days_until} Day#{days_until == 1 ? '' : 's'} — #{date}"
    html    = class_reminder_html(first_name, date, time, instructor, days_until, frontend_url)

    send_email(to: student_email, subject: subject, html: html)

  rescue => e
    Rails.logger.error "ClassReminder email error: #{e.message}"
  end

  # ── SendGrid API Send ────────────────────────────────────────
  def self.send_email(to:, subject:, html:)
    uri  = URI('https://api.sendgrid.com/v3/mail/send')
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true

    request = Net::HTTP::Post.new(uri.path)
    request['Authorization'] = "Bearer #{SENDGRID_API_KEY}"
    request['Content-Type']  = 'application/json'

    request.body = {
      personalizations: [{ to: [{ email: to }] }],
      from:    { email: FROM_EMAIL, name: FROM_NAME },
      subject: subject,
      content: [{ type: 'text/html', value: html }]
    }.to_json

    response = http.request(request)

    if response.code.to_i.between?(200, 299)
      Rails.logger.info "SendGrid email sent to #{to}: #{subject}"
    else
      Rails.logger.error "SendGrid error #{response.code}: #{response.body}"
    end
  end

  # ── Time Format Helper ───────────────────────────────────────
  def self.format_time(raw)
    return '--' unless raw
    map = {
      '09:00' => '9:00 AM – 11:00 AM',
      '11:00' => '11:00 AM – 1:00 PM',
      '14:00' => '2:00 PM – 4:00 PM'
    }
    s = raw.to_s.strip

    t = if s.include?('T')
      # ISO format: "2000-01-01T09:00:00.000Z"
      s.match(/T(\d{2}:\d{2})/)&.[](1)
    elsif s.include?(' ')
      # Rails Time object: "2000-01-01 09:00:00 UTC"
      s.match(/\s(\d{2}:\d{2})/)&.[](1)
    elsif s.length >= 5
      # Plain time: "09:00:00" or "09:00"
      s[0,5]
    else
      s
    end

    map[t] || t || '--'
  end

  # ── Email Templates ──────────────────────────────────────────
  def self.booking_confirmation_html(first_name, date, time, instructor, class_type, frontend_url)
    <<~HTML
      <!DOCTYPE html>
      <html>
      <head><meta charset="UTF-8"/><meta name="viewport" content="width=device-width,initial-scale=1.0"/></head>
      <body style="margin:0;padding:0;background:#f1f5f9;font-family:'Helvetica Neue',Arial,sans-serif;">
        <div style="max-width:560px;margin:32px auto;background:white;border-radius:16px;overflow:hidden;box-shadow:0 4px 24px rgba(0,0,0,0.08);">
          <div style="background:#1E293B;padding:28px 32px;">
            <div style="font-size:22px;font-weight:700;color:white;">DSKS Imkeda</div>
            <div style="font-size:12px;color:#94a3b8;margin-top:4px;">Imkeda Driving School Keramat</div>
          </div>
          <div style="background:#10b981;padding:16px 32px;">
            <div style="font-size:14px;font-weight:600;color:white;">✓ Booking Confirmed!</div>
          </div>
          <div style="padding:32px;">
            <p style="font-size:15px;color:#1e293b;margin:0 0 20px;">Hi <strong>#{first_name}</strong>,</p>
            <p style="font-size:14px;color:#475569;line-height:1.6;margin:0 0 24px;">Your driving class has been successfully confirmed. Here are your booking details:</p>
            <div style="background:#f8fafc;border:1px solid #e2e8f0;border-radius:12px;padding:20px;margin-bottom:24px;">
              <table style="width:100%;border-collapse:collapse;">
                <tr><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Date</td><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{date}</td></tr>
                <tr><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Time</td><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{time}</td></tr>
                <tr><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Instructor</td><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{instructor}</td></tr>
                <tr><td style="padding:8px 0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Class Type</td><td style="padding:8px 0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{class_type}</td></tr>
              </table>
            </div>
            <div style="background:#eff6ff;border:1px solid #bfdbfe;border-radius:10px;padding:14px 16px;margin-bottom:24px;">
              <p style="font-size:13px;color:#1e40af;margin:0;line-height:1.6;">
                📋 Please remember to bring your <strong>L License (LDL)</strong>, <strong>IC (Identity Card)</strong> and arrive <strong>10 minutes early</strong>.
              </p>
            </div>
            <div style="text-align:center;margin-bottom:24px;">
              <a href="#{frontend_url}" style="display:inline-block;background:#1E293B;color:white;padding:12px 28px;border-radius:10px;font-size:14px;font-weight:600;text-decoration:none;">View My Schedule →</a>
            </div>
            <p style="font-size:12px;color:#94a3b8;text-align:center;margin:0;">If you need to cancel, please login and cancel at least 24 hours before your class.</p>
          </div>
          <div style="background:#f8fafc;border-top:1px solid #e2e8f0;padding:16px 32px;text-align:center;">
            <p style="font-size:11px;color:#94a3b8;margin:0;">DSKS Imkeda Driving School Keramat &middot; Est. 1988</p>
          </div>
        </div>
      </body>
      </html>
    HTML
  end

  def self.class_reminder_html(first_name, date, time, instructor, days_until, frontend_url)
    <<~HTML
      <!DOCTYPE html>
      <html>
      <head><meta charset="UTF-8"/><meta name="viewport" content="width=device-width,initial-scale=1.0"/></head>
      <body style="margin:0;padding:0;background:#f1f5f9;font-family:'Helvetica Neue',Arial,sans-serif;">
        <div style="max-width:560px;margin:32px auto;background:white;border-radius:16px;overflow:hidden;box-shadow:0 4px 24px rgba(0,0,0,0.08);">
          <div style="background:#1E293B;padding:28px 32px;">
            <div style="font-size:22px;font-weight:700;color:white;">DSKS Imkeda</div>
            <div style="font-size:12px;color:#94a3b8;margin-top:4px;">Imkeda Driving School Keramat</div>
          </div>
          <div style="background:#f59e0b;padding:16px 32px;">
            <div style="font-size:14px;font-weight:600;color:white;">🔔 Reminder: Your class is in #{days_until} day#{days_until == 1 ? '' : 's'}!</div>
          </div>
          <div style="padding:32px;">
            <p style="font-size:15px;color:#1e293b;margin:0 0 20px;">Hi <strong>#{first_name}</strong>,</p>
            <p style="font-size:14px;color:#475569;line-height:1.6;margin:0 0 24px;">Just a friendly reminder that you have a driving class coming up soon!</p>
            <div style="background:#f8fafc;border:1px solid #e2e8f0;border-radius:12px;padding:20px;margin-bottom:24px;">
              <table style="width:100%;border-collapse:collapse;">
                <tr><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Date</td><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{date}</td></tr>
                <tr><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Time</td><td style="padding:8px 0;border-bottom:1px solid #e2e8f0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{time}</td></tr>
                <tr><td style="padding:8px 0;font-size:11px;font-weight:600;color:#94a3b8;text-transform:uppercase;">Instructor</td><td style="padding:8px 0;text-align:right;font-size:13px;font-weight:600;color:#1e293b;">#{instructor}</td></tr>
              </table>
            </div>
            <div style="background:#f0fdf4;border:1px solid #bbf7d0;border-radius:10px;padding:14px 16px;margin-bottom:24px;">
              <p style="font-size:13px;font-weight:600;color:#166534;margin:0 0 8px;">Before your class, make sure you have:</p>
              <p style="font-size:13px;color:#15803d;margin:0;line-height:1.8;">
                ✅ L License (LDL) — valid and not expired<br/>
                ✅ IC (Identity Card)<br/>
                ✅ Comfortable clothing and closed shoes<br/>
                ✅ Arrive 10 minutes early
              </p>
            </div>
            <div style="text-align:center;margin-bottom:24px;">
              <a href="#{frontend_url}" style="display:inline-block;background:#1E293B;color:white;padding:12px 28px;border-radius:10px;font-size:14px;font-weight:600;text-decoration:none;">View My Schedule →</a>
            </div>
            <p style="font-size:12px;color:#94a3b8;text-align:center;margin:0;">Need to cancel? Please login and cancel at least 24 hours before your class.</p>
          </div>
          <div style="background:#f8fafc;border-top:1px solid #e2e8f0;padding:16px 32px;text-align:center;">
            <p style="font-size:11px;color:#94a3b8;margin:0;">DSKS Imkeda Driving School Keramat &middot; Est. 1988</p>
          </div>
        </div>
      </body>
      </html>
    HTML
  end
end