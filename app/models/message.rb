class Message < ApplicationRecord
  KINDS = %w[confirmation reminder payment_chaser delivery_issue_reply customer_issue].freeze
  STATUSES = %w[draft approved sent rejected received].freeze

  belongs_to :order
  belongs_to :in_reply_to, class_name: "Message", optional: true
  has_many :replies, class_name: "Message", foreign_key: :in_reply_to_id, dependent: :nullify, inverse_of: :in_reply_to

  validates :kind, inclusion: { in: KINDS }
  validates :status, inclusion: { in: STATUSES }
  validates :direction, inclusion: { in: %w[outbound inbound] }
  validates :body, presence: true

  scope :outbound, -> { where(direction: "outbound") }
  scope :inbound, -> { where(direction: "inbound") }

  # Simulated send: nothing leaves the app. The message moves to the outbox as "sent".
  def deliver! = update!(status: "sent", sent_at: Time.current)
end
