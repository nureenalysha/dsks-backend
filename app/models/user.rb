class User < ApplicationRecord
  self.primary_key = 'user_id'
  self.table_name  = 'users'

  has_one :student
  has_one :admin
end