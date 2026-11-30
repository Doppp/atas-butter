class DeliveryZone < ApplicationRecord
  validates :name, presence: true
  validates :fee_cents, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validate :prefixes_are_digits

  # Longest matching prefix wins; otherwise the default zone.
  def self.for_postcode(postcode)
    code = postcode.to_s.gsub(/\D/, "")
    zones = all.to_a
    zones.reject(&:default_zone)
         .flat_map { |z| z.prefixes.map { |p| [ p, z ] } }
         .select { |p, _| code.start_with?(p) }
         .max_by { |p, _| p.length }&.last || zones.find(&:default_zone)
  end

  private

  def prefixes_are_digits
    errors.add(:prefixes, "must be digit strings") unless prefixes.is_a?(Array) && prefixes.all? { |p| p.to_s.match?(/\A\d{2,6}\z/) }
  end
end
