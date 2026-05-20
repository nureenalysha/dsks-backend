class StudentProfile < ApplicationRecord
  self.primary_key = 'profile_id'
  self.table_name  = 'student_profile'

  belongs_to :student, foreign_key: 'student_id'
end