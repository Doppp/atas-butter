# Fictional business contact details for customer messages (config/catalog.yml → business).
module Business
  def self.details = @details ||= YAML.load_file(Rails.root.join("config/catalog.yml")).fetch("business").freeze
  def self.[](key) = details.fetch(key.to_s)
end
