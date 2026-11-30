class PromoEligibility < ApplicationRecord
  belongs_to :promo
  normalizes :email, with: ->(e) { e.strip.downcase }
  validates :email, presence: true, uniqueness: { scope: :promo_id }
end
