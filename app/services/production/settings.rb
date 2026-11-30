module Production
  # Typed access to config/production.yml.
  class Settings
    Stage = Data.define(:key, :offset_days, :time, :label)

    attr_reader :delivery_weekday, :stages, :raw_butter_per_churn_g, :max_churns_per_week,
                :cream_to_butter_yield, :culture_per_churn_g, :buttermilk_per_churn_ml,
                :shelf_life_days, :leftover_usable_days, :count_pending_orders

    def self.current = @current ||= new(Rails.application.config_for(:production))
    def self.reset! = @current = nil

    # Temporarily override settings (used by tests and what-if planning).
    def self.with(**overrides)
      previous = @current
      @current = new(current.to_h.merge(overrides))
      yield
    ensure
      @current = previous
    end

    def initialize(config)
      c = config.to_h.deep_symbolize_keys
      @raw = c
      @delivery_weekday = c.fetch(:delivery_weekday).to_s
      @stages = c.fetch(:stages).map do |key, s|
        s = s.to_h.symbolize_keys
        Stage.new(key: key.to_sym, offset_days: Integer(s.fetch(:offset_days)), time: s[:time], label: s.fetch(:label))
      end
      @raw_butter_per_churn_g = BigDecimal(c.fetch(:raw_butter_per_churn_g).to_s)
      @max_churns_per_week = Integer(c.fetch(:max_churns_per_week))
      @cream_to_butter_yield = BigDecimal(c.fetch(:cream_to_butter_yield).to_s)
      @culture_per_churn_g = BigDecimal(c.fetch(:culture_per_churn_g).to_s)
      @buttermilk_per_churn_ml = BigDecimal(c.fetch(:buttermilk_per_churn_ml).to_s)
      @shelf_life_days = Integer(c.fetch(:shelf_life_days))
      @leftover_usable_days = Integer(c.fetch(:leftover_usable_days))
      @count_pending_orders = ActiveModel::Type::Boolean.new.cast(c.fetch(:count_pending_orders))
    end

    def to_h = @raw.dup

    def stage(key) = stages.find { |s| s.key == key.to_sym } || raise(KeyError, "unknown stage #{key}")

    def cream_per_churn_g = raw_butter_per_churn_g / cream_to_butter_yield

    def delivery_wday = Date::DAYNAMES.index(delivery_weekday.capitalize) || raise(ArgumentError, "bad weekday")
  end
end
