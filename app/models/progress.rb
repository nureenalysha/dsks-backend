class Progress < ApplicationRecord
  self.primary_key = 'progress_id'
  self.table_name  = 'progress'

  belongs_to :student, foreign_key: 'student_id'
end