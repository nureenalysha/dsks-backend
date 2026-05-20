class Student < ApplicationRecord
  self.primary_key = 'student_id'
  self.table_name  = 'students'

  belongs_to :user,            foreign_key: 'user_id'
  has_one    :student_profile, foreign_key: 'student_id'
  has_one    :progress,        foreign_key: 'student_id'
  has_many   :bookings,        foreign_key: 'student_id'
end