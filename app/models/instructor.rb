class Instructor < ApplicationRecord
  self.primary_key = 'instructor_id'
  self.table_name  = 'instructors'

  has_many :schedules, foreign_key: 'instructor_id'
end