class Customer < ApplicationRecord
  has_many :orders, dependent: :restrict_with_error
  normalizes :email, with: ->(e) { e.strip.downcase }
  validates :name, presence: true
  validates :email, presence: true, uniqueness: true
end
