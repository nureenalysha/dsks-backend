# app/mailers/application_mailer.rb
class ApplicationMailer < ActionMailer::Base
  default from: 'DSKS Imkeda <onboarding@resend.dev>'
  layout 'mailer'
end