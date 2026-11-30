# Appointments page (one day column per provider, the EA "table" view, rendered
# server side from the URL's date and filters) and the appointment dialog forms
# used by both calendar pages.
class AppointmentsController < ApplicationController
  include CalendarPage
  include EventForm

  DAY_COUNTS = [ 1, 3, 7 ].freeze

  # GET /appointments?date=&days=&providers[]=(working|all|id)&services[]=&statuses[]=
  # Without providers, or with "working", only working stylists get a column;
  # ticked stylists ("all" for every one) always get one. Without services every
  # service is shown. A lone blank value means nothing is ticked. A stylist sees
  # only themselves.
  def index
    return unless require_backend_page!(:appointments)

    @date = Date.parse(params[:date].to_s) rescue Date.current
    @days = DAY_COUNTS.include?(params[:days].to_i) ? params[:days].to_i : 1
    @statuses = AppointmentStatus.rows
    @selected_statuses = params.key?(:statuses) ? Array(params[:statuses]) : default_statuses
    @providers = visible_providers.to_a
    @services = Service.joins(:provider_links).distinct.order(:name).to_a
    @show_provider_filter = session[:role_slug] != Role::PROVIDER
    @provider_ids = ticked_ids(:providers) if @show_provider_filter
    @provider_ids = nil if @provider_ids&.include?("working")
    @provider_ids = @providers.map(&:id) if @provider_ids&.include?("all")
    @service_ids = ticked_ids(:services)
    @columns = build_columns
    backend_page_vars(page_title: helpers.lang("appointments"), active_menu: "appointments")
    script_vars(edit_appointment: edit_appointment_var, first_weekday: Setting.get("first_weekday"), **popover_script_vars)
    html_vars(appointment_statuses: @statuses)
    render :index
  end

  # GET /appointments/new?start=&end=&provider_id=&service_id=
  # GET /appointments/new?from=ID&start=&provider_id= (Book again) copies that
  # appointment's client, service, length and notes to the slot given, in the
  # stylist's column clicked (else the same stylist).
  def new
    head :forbidden and return if cannot?(:add, :appointments)

    if params[:from].present?
      copy_appointment(Appointment.appointments.find(params[:from]))
    else
      @appointment = Appointment.new(start_datetime: params[:start].presence, end_datetime: params[:end].presence,
                                     id_users_provider: params[:provider_id].presence, id_services: params[:service_id].presence)
      @customer = User.new
      load_form_data
      default_service_for_provider
      default_times
    end
    render_form :form
  end

  # GET /appointments/free?provider_id=&service_id=&duration=&exclude=&month=YYYY-MM
  # GET /appointments/free?provider_id=&service_id=&duration=&exclude=&date=YYYY-MM-DD
  # The dialog's free slot lookup, from the stylist's diary alone (no public
  # notice or future booking limits). A month answers { free: [dates with a gap
  # for the length], full: [working days without one] }, past and closed days
  # left out; a date answers { hours: ["HH:MM", ...] }. The service gives the
  # step between start times; exclude is the appointment being edited.
  def free
    head :forbidden and return if cannot?(:add, :appointments)
    ensure_event_permission!(params[:provider_id])

    provider = User.providers.find(params[:provider_id])
    duration = params[:duration].to_i
    head :bad_request and return unless duration.positive?

    interval = Service.find_by(id: params[:service_id])&.slot_interval.to_i
    lookup = { interval: interval.positive? ? interval : 15, exclude_appointment_id: params[:exclude].presence }
    engine = Availability::Engine.new

    if params[:month].present?
      first = Date.strptime(params[:month], "%Y-%m")
      last = first.end_of_month
      engine.preload([ provider ], first, last)
      free, full = [], []
      (first..last).each do |day|
        next if day < BookingWindows.business_today

        date = day.strftime("%Y-%m-%d")
        next unless engine.working?(date, provider)

        (engine.free_hours(date, provider, duration, **lookup).any? ? free : full) << date
      end
      render json: { free: free, full: full }
    elsif params[:date].present?
      render json: { hours: engine.free_hours(params[:date], provider, duration, **lookup) }
    else
      head :bad_request
    end
  rescue ArgumentError
    head :bad_request
  end

  # GET /appointments/:id/edit
  def edit
    head :forbidden and return if cannot?(:edit, :appointments)

    @appointment = Appointment.appointments.find(params[:id])
    ensure_event_permission!(@appointment.id_users_provider)
    @customer = @appointment.customer || User.new
    load_form_data
    render_form :form
  end

  # POST /appointments, PATCH /appointments/:id
  def create = save
  def update = save

  # GET /appointments/:id/remove?kind=cancel|delete - the reason and notify form.
  def remove_form
    head :forbidden and return if cannot?(:delete, :appointments)

    @kind = params[:kind] == "delete" ? "delete" : "cancel"
    head :forbidden and return if @kind == "delete" && !delete_access?

    @appointment = Appointment.appointments.find(params[:id])
    ensure_event_permission!(@appointment.id_users_provider)
    render_form :remove
  end

  # POST /appointments/:id/remove
  def remove
    appointment = Appointment.appointments.find(params[:id])
    kind = params[:kind] == "delete" ? "delete" : "cancel"
    remove_appointment_record(appointment, kind: kind, reason: params[:cancellation_reason].to_s,
                              notify_users: boolean_param(params.fetch(:notify_users, true)))
    render_saved(nil)
  rescue ArgumentError => e
    @appointment = appointment
    @kind = kind
    @error = e.message
    render_form :remove, status: :unprocessable_entity
  end

  private

  def default_statuses
    @statuses.reject { |status| %w[cancelled rescheduled].include?(status["kind"]) }.map { |status| status["name"] }
  end

  # The ticked values of a tick-box filter: nil when the URL does not name it,
  # ids as integers ("working" and "all" kept as they are), blanks dropped.
  def ticked_ids(key)
    return nil unless params.key?(key)

    Array(params[key]).reject(&:blank?).map { |value| %w[working all].include?(value) ? value : value.to_i }
  end

  # The day links' filters in their shortest form, as utils/tick_filter sends
  # them: every stylist is "all", every service the default (not sent), none
  # ticked a lone blank. Keeps the URL within the login return address limit.
  def provider_param
    return nil unless @provider_ids
    return [ "all" ] if @providers.any? && (@providers.map(&:id) - @provider_ids).empty?

    @provider_ids.presence || [ "" ]
  end

  def service_param
    return nil if @service_ids.nil? || (@services.map(&:id) - @service_ids).empty?

    @service_ids.presence || [ "" ]
  end
  helper_method :provider_param, :service_param

  def edit_appointment_var
    return nil if params[:appointment_hash].blank?

    record = Appointment.find_by(booking_hash: params[:appointment_hash].to_s)
    record && EaRows.appointment_row(record)
  end

  # [{ date:, days: [ProviderDay], not_working: [providers] }] for each shown date.
  def build_columns
    dates = (0...@days).map { |offset| @date + offset }
    providers = @provider_ids ? @providers.select { |p| @provider_ids.include?(p.id) } : @providers
    range = dates.first.beginning_of_day..dates.last.end_of_day
    appointments = role_events(Appointment.appointments.where(start_datetime: range).includes(:provider, :service, :customer, :appointment_status))
                   .select { |a| a.status.blank? || @selected_statuses.include?(a.status) }
                   .select { |a| @service_ids.nil? || @service_ids.include?(a.id_services) }
    unavailabilities = role_events(Appointment.unavailabilities.where("start_datetime <= ? AND end_datetime >= ?", range.end, range.begin)
                                              .includes(:provider, :unavailability_type))
    # Entries carry the calendar popover's data, unread message counts included.
    @unread_counts = Message.unread_counts_for(appointments.filter_map(&:id_users_customer).uniq)
    blocked = BlockedPeriod.for_period(dates.first, dates.last).to_a

    dates.map do |date|
      days = providers.map do |provider|
        ProviderDay.new(provider, date,
                        appointments: appointments.select { |a| a.id_users_provider == provider.id && a.start_datetime.to_date == date },
                        unavailabilities: unavailabilities.select { |u| u.id_users_provider == provider.id && u.start_datetime.to_date <= date && u.end_datetime.to_date >= date },
                        blocked_periods: blocked.select { |b| b.start_datetime.to_date <= date && b.end_datetime.to_date >= date })
      end
      shown, not_working = days.partition { |day| @provider_ids || day.shown? }
      { date: date, days: shown, not_working: not_working.map(&:provider) }
    end
  end

  def role_events(scope)
    case session[:role_slug]
    when Role::PROVIDER then scope.where(id_users_provider: session[:user_id])
    when Role::ASSISTANT then scope.where(id_users_provider: assistant_provider_ids)
    else scope
    end.to_a
  end

  def save
    data = appointment_params
    data["id"] = params[:id] if params[:id].present?
    data["start_datetime"] = parse_event_datetime(data["start_datetime"])
    data["end_datetime"] = end_from_duration(data["start_datetime"])
    data["is_unavailability"] = 0
    customer = customer_params
    customer = nil if customer.values_at("id", "name", "email").all?(&:blank?)

    result = store_appointment(data, customer, repeat_params,
                               notify_users: boolean_param(params.fetch(:notify_users, true)),
                               force_save: boolean_param(params.fetch(:force_save, false)))
    render_saved(helpers.lang("appointment_saved"), skipped: result[:skipped])
  rescue EventSaving::Conflict => e
    reload_form(data, customer)
    @error = e.message
    @force_save = true
    render_form :form, status: :unprocessable_entity
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    reload_form(data, customer)
    @error = e.message
    render_form :form, status: :unprocessable_entity
  end

  # The form posts a length in minutes; the end is the start plus that length.
  def end_from_duration(start)
    return if start.blank?

    (Time.zone.parse(start) + posted_duration.to_i.minutes).strftime("%Y-%m-%d %H:%M:%S")
  end

  def posted_duration = params.dig(:appointment, :duration)

  def appointment_params
    params.require(:appointment).permit(*(EventSaving::APPOINTMENT_FIELDS + EventSaving::PAYMENT_FIELDS).map(&:to_sym))
          .to_h.except("id")
  end

  def customer_params
    params.fetch(:customer, {}).permit(*EventSaving::CUSTOMER_FIELDS.map(&:to_sym)).to_h
  end

  def repeat_params
    params.fetch(:repeat, {}).permit(:rule, :ends, :ends_on, :count).to_h
  end

  # Rebuild the form objects from the posted values after an error.
  def reload_form(data, customer)
    @appointment = params[:id].present? ? Appointment.find(params[:id]) : Appointment.new
    @appointment.assign_attributes(data.slice(*EventSaving::APPOINTMENT_FIELDS).except("id", "is_unavailability"))
    @duration = posted_duration
    @customer = User.new(customer.to_h.except("id"))
    @customer.id = customer["id"].presence if customer
    load_form_data
  end

  def copy_appointment(source)
    ensure_event_permission!(source.id_users_provider)
    provider_id = params[:provider_id].presence || source.id_users_provider
    ensure_event_permission!(provider_id)
    @appointment = Appointment.new(start_datetime: params[:start].presence, id_users_provider: provider_id,
                                   id_services: source.id_services, notes: source.notes)
    @duration = source.duration_minutes
    @customer = source.customer || User.new
    load_form_data
  end

  # A free slot click names the provider but no service. The provider list in
  # the form follows the service, so start on one this provider offers.
  def default_service_for_provider
    return if @appointment.id_services.present?

    provider = @providers.find { |candidate| candidate.id == @appointment.id_users_provider }
    return unless provider

    offered = provider.services.map(&:id)
    @appointment.id_services = @services.find { |service| offered.include?(service.id) }&.id
  end

  # The duration of the chosen (else the first offered) service. Without a
  # start the dialog's picker finds the slot; a free slot click passes only the start.
  def default_times
    duration = (@appointment.service || @services.first)&.duration || 60
    if @appointment.start_datetime.blank?
      @duration = duration
    else
      @appointment.end_datetime ||= @appointment.start_datetime + duration.minutes
    end
  end

  def load_form_data
    @providers = providers_for_form.to_a
    service_ids = @providers.flat_map { |provider| provider.services.map(&:id) }.uniq
    @services = Service.where(id: service_ids).includes(:category).order(:is_private, :name).to_a
    @statuses = AppointmentStatus.rows
    @customers = User.customers.order(updated_at: :desc).limit(50).to_a
    if Setting.get("limit_customer_access") == "1" && session[:role_slug] == Role::PROVIDER
      @customers = @customers.select { |customer| customer_access?(customer.id) }
    end
    html_vars(**field_display_flags)
  end
end
