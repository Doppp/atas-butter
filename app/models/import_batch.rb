class ImportBatch < ApplicationRecord
  SOURCES = %w[shopify_csv shopify_json google_form_csv sample].freeze
  has_many :orders, dependent: :nullify
  validates :source, inclusion: { in: SOURCES }
end
