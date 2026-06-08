# config/initializers/resend.rb
require 'resend'
Resend.api_key = ENV['RESEND_API_KEY'] if ENV['RESEND_API_KEY']