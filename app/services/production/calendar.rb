module Production
  # The weekly production rhythm, anchored on the delivery Friday:
  #   Sat 23:59 order cut-off → Mon ferment → Wed churn → Thu flavour & pack → Fri deliver/pickup.
  # Slots from Monday to Sunday of that week belong to the Friday's production run
  # (Mon–Thu round forward to Friday, Sat/Sun pickups round back to it).
  class Calendar
    attr_reader :delivery_date

    def self.settings = Settings.current

    def self.delivery_friday_for(date)
      diff = (date.wday - settings.delivery_wday) % 7
      diff <= 2 ? date - diff : date + (7 - diff)
    end

    def self.slot_dates_for(friday) = (friday - 4)..(friday + 2)

    # The first delivery Friday whose order cut-off has not passed at `time`.
    def self.next_open_delivery_date(time = Time.current)
      friday = delivery_friday_for(time.to_date)
      friday += 7 while new(friday).order_cutoff_at < time
      friday
    end

    # The run happening this week (in production Mon–Thu, delivering Friday),
    # or the next one once this week's Friday has passed.
    def self.current_delivery_date(today = Date.current)
      friday = delivery_friday_for(today)
      friday < today ? friday + 7 : friday
    end

    def initialize(delivery_date)
      @delivery_date = delivery_date.to_date
    end

    def settings = self.class.settings

    def date_for(stage_key) = delivery_date + settings.stage(stage_key).offset_days

    def order_cutoff_at
      stage = settings.stage(:order_cutoff)
      Time.zone.parse("#{date_for(:order_cutoff)} #{stage.time || '23:59'}").end_of_minute
    end

    def best_before = date_for(:churn) + settings.shelf_life_days

    def accepting_orders?(time = Time.current) = time <= order_cutoff_at

    def schedule
      settings.stages.map do |s|
        { stage: s.key.to_s, label: s.label, date: date_for(s.key), time: s.time }
      end
    end

    # Latest day to place a supplier order so it arrives by `needed_on`.
    # Lead time counts working days unless the supplier also delivers at weekends.
    def self.order_by(needed_on, lead_time_days, weekends: false)
      weekend = ->(d) { !weekends && (d.saturday? || d.sunday?) }
      day = needed_on
      remaining = lead_time_days
      while remaining.positive?
        day -= 1
        remaining -= 1 unless weekend.(day)
      end
      day -= 1 while weekend.(day)
      day
    end
  end
end
