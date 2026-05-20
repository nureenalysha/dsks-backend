class Booking < ApplicationRecord
  self.primary_key = 'booking_id'
  self.table_name  = 'bookings'

  belongs_to :student,  foreign_key: 'student_id'
  belongs_to :schedule, foreign_key: 'schedule_id'
end