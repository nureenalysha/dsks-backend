class LicenseHistory < ApplicationRecord
  self.table_name  = 'license_history'
  self.inheritance_column = :_type_disabled  # disable STI — 'type' is a data column here

  belongs_to :student, foreign_key: 'student_id'

  validates :type,        inclusion: { in: %w[ldl computer_test] }
  validates :status,      inclusion: { in: %w[active expired] }
  validates :expiry_date, presence: true
end