class Admin < ApplicationRecord
  self.primary_key = 'admin_id'
  self.table_name  = 'admins'

  belongs_to :user, foreign_key: 'user_id'
end