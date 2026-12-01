# The event dialogs' free slot lookup for one or several stylists and a length
# in minutes: a time counts when every stylist is free at it. The appointment or
# busy time being edited (exclude) is left out of each stylist's own diary, a
# team busy time row by row.
class FreeSlotLookup
  def initialize(providers, duration, interval: 15, exclude: nil)
    @providers = providers
    @duration = duration
    @interval = interval
    @excluded = excluded_rows(exclude)
    @engine = Availability::Engine.new
  end

  # "HH:MM" start times on the date at which every stylist is free for the length.
  def hours(date)
    @providers.map { |provider| free_hours(date, provider) }.reduce(:&)
  end

  # { free: [dates with a common gap], full: [dates every stylist works without
  # one] } for the month starting on first; past and closed days are left out.
  def days(first)
    last = first.end_of_month
    @engine.preload(@providers, first, last)
    result = { free: [], full: [] }
    (first..last).each do |day|
      next if day < BookingWindows.business_today

      date = day.strftime("%Y-%m-%d")
      next unless @providers.all? { |provider| @engine.working?(date, provider) }

      result[hours(date).any? ? :free : :full] << date
    end
    result
  end

  private

  def free_hours(date, provider)
    @engine.free_hours(date, provider, @duration, interval: @interval, exclude_appointment_id: @excluded[provider.id])
  end

  # Stylist id => the id of their row of the event being edited.
  def excluded_rows(exclude)
    record = exclude && Appointment.find_by(id: exclude)
    return {} unless record

    rows = record.unavailability_group.present? ? Appointment.unavailabilities.where(unavailability_group: record.unavailability_group) : [ record ]
    rows.to_h { |row| [ row.id_users_provider, row.id ] }
  end
end
