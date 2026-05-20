class Schedule < ApplicationRecord
  self.primary_key = 'schedule_id'
  self.table_name  = 'schedules'

  belongs_to :instructor, foreign_key: 'instructor_id'
  has_many   :bookings,   foreign_key: 'schedule_id'
end