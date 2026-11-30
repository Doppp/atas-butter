class ImportBatch < ApplicationRecord
  SOURCES = %w[shopify_csv shopify_json sample].freeze
  has_many :orders, dependent: :nullify
  validates :source, inclusion: { in: SOURCES }
end
