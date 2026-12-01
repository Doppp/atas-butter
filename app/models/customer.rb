class Customer < ApplicationRecord
  has_many :orders, dependent: :restrict_with_error
  normalizes :email, with: ->(e) { e.strip.downcase }
  validates :name, presence: true
  validates :email, presence: true, uniqueness: true

  # Privacy by default: lists, previews and agent proposals show masked details.
  # Full contact details appear only on an order page, on request, and the reveal is logged.
  # Business names (B2B accounts) aren't personal data, so they show in full; their contacts stay masked.
  def display_name
    return name if business?

    first, *rest = name.to_s.split
    [ first, rest.last&.first&.then { |i| "#{i}." } ].compact.join(" ")
  end

  def masked_email
    local, domain = email.to_s.split("@", 2)
    return "•••" unless domain
    "#{local[0, 2]}•••@#{domain}"
  end

  def masked_phone = phone.present? ? "•••• #{phone.gsub(/\D/, '')[-4..]}" : nil
end
