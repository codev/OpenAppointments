# Notification dispatch orchestrator. Appointment events select the matching
# Notification templates; each template fans out to its audiences over its
# ticked, enabled channels as Message rows delivered by MessageDeliveryJob.
# Recipient failures are logged, never raised (EA behaviour).
module Notifications
  module_function

  # settings param kept for call-site compatibility; company data now comes from
  # Setting directly.
  def appointment_saved(appointment, service, provider, customer, _settings = nil,
                        manage_mode: false, previous_status_id: nil)
    trigger = save_trigger(appointment, manage_mode, previous_status_id)
    dispatch(trigger, appointment, service, provider, customer)
  end

  def appointment_deleted(appointment, service, provider, customer, _settings = nil, reason: nil)
    dispatch(:cancelled, appointment, service, provider, customer, reason: reason)
  end

  # A status change to a cancelled kind fires cancelled, to no show fires missed.
  def save_trigger(appointment, manage_mode, previous_status_id)
    if manage_mode && previous_status_id != appointment.status_id
      return :cancelled if %w[cancelled late_cancel].include?(appointment.status_kind)
      return :missed if appointment.status_kind == "no_show"
    end
    manage_mode ? :updated : :created
  end

  def dispatch(trigger, appointment, service, provider, customer, reason: nil)
    return unless Messaging.enabled?

    Notification.for_trigger(trigger).find_each do |notification|
      next if trigger == :cancelled && !notification.applies_to_cancellation?(appointment)

      deliver_notification(notification, appointment, service, provider, customer, reason: reason)
    end
    Waitlist.slot_freed(appointment) if trigger == :cancelled
  end

  # A waiting list notice: the signup is the recipient, linked to their
  # customer record when the email matches one.
  def waitlist_notice(trigger, entry, context)
    customer_id = User.customers_by_contact(email: entry.email).first&.id
    Notification.for_trigger(trigger).find_each do |notification|
      enabled_channels(notification).each do |channel_key|
        deliver("#{notification.title} to waitlist", nil) do
          queue_for(notification, Messaging.channel(channel_key), entry, "waitlist", context, customer_id: customer_id)
        end
      end
    end
  end

  # An incoming message from a known customer goes to the customer's stylist:
  # the provider of their next upcoming appointment, or of the most recent one.
  # The customer audience is skipped; nobody is told about their own message.
  def customer_message_received(message)
    customer = message.customer
    return unless customer && Messaging.enabled?

    provider = stylist_for(customer)
    context = Messaging::Template.customer_message_context(customer: customer)
    Notification.for_trigger(:customer_message).find_each do |notification|
      recipients(notification, provider, nil).each do |user, audience|
        enabled_channels(notification).each do |channel_key|
          deliver("#{notification.title} to #{audience}", nil) do
            queue_for(notification, Messaging.channel(channel_key), user, audience, context)
          end
        end
      end
    end
  end

  # Customer answered an extra question: a booking filled in new answers
  # ({"custom_field_2" => "text"}). Each template sends the answers to its
  # ticked questions that are long enough, to the booking's stylist and the
  # admins. The customer audience is skipped; nobody is told their own answer.
  def extra_questions_answered(customer, answers, appointment:)
    return unless customer && answers.present? && Messaging.enabled?

    provider = appointment.provider
    Notification.for_trigger(:extra_question_answered).find_each do |notification|
      lines = Messaging::Template.answer_lines(notification.answers_to_send(answers))
      next if lines.empty?

      recipients(notification, provider, nil).each do |user, audience|
        context = Messaging::Template.appointment_context(
          appointment: appointment, service: appointment.service, provider: provider, customer: customer,
          recipient_timezone: user.effective_timezone, link_path: "/calendar/reschedule/#{appointment.booking_hash}"
        ).merge("New Answers" => lines)
        enabled_channels(notification).each do |channel_key|
          deliver("#{notification.title} to #{audience}", appointment) do
            queue_for(notification, Messaging.channel(channel_key), user, audience, context,
                      appointment: appointment, customer_id: customer.id)
          end
        end
      end
    end
  end

  def stylist_for(customer, now = Time.current)
    upcoming, latest = Appointment.next_and_latest(Appointment.appointments.active.where(id_users_customer: customer.id), now)
    (upcoming || latest)&.provider
  end

  # Due coming-up notifications (ReminderScanJob / openappointments:reminders).
  def scan_coming_up(now = Time.current)
    return unless Messaging.enabled?

    Notification.coming_up.find_each do |notification|
      due_appointments(notification, now).each do |appointment|
        next unless NotificationDispatch.record!(notification, appointment)

        deliver_notification(notification, appointment,
                             appointment.service, appointment.provider, appointment.customer)
      end
    end
  end

  # Launch day, just before debug mode goes off: records every reminder the
  # next scan would send as already sent (10to8 sent it, or debug mode held it
  # back). Returns how many were (or, on a dry run, would be) marked.
  def mark_due_reminders_sent(now = Time.current, dry_run: false)
    Notification.coming_up.sum do |notification|
      due = due_appointments(notification, now).reject { |appointment| NotificationDispatch.recorded?(notification, appointment) }
      due.each { |appointment| NotificationDispatch.record!(notification, appointment) } unless dry_run
      due.size
    end.tap { |count| Activity.reminders_marked(count) unless dry_run }
  end

  # Stored starts are the stylist's wall clock, so the query brackets the
  # window by a day each side and the zone-aware checks decide.
  def due_appointments(notification, now)
    horizon = now + notification.lead_days.days + notification.lead_hours.hours + 2.days
    Appointment.appointments
               .where(start_datetime: (now - 1.day)..horizon)
               .not_kind(AppointmentStatus::FREE_SLOT_KINDS + %w[no_show])
               .includes(:service, :provider, :customer)
               .reject { |appointment| BookingPayment.checkout?(appointment) }
               .select { |appointment| BookingWindows.starts_at(appointment) >= now && send_at(notification, appointment) <= now }
  end

  # When the reminder is due, on the stylist's clock.
  def send_at(notification, appointment)
    start_at = BookingWindows.starts_at(appointment)
    if notification.lead_mode == "day_at"
      date = start_at.to_date - notification.lead_days
      hour, minute = notification.send_time.split(":").map(&:to_i)
      start_at.time_zone.local(date.year, date.month, date.day, hour, minute)
    else
      start_at - notification.lead_days.days - notification.lead_hours.hours
    end
  end

  def deliver_notification(notification, appointment, service, provider, customer, reason: nil)
    recipients(notification, provider, customer).each do |user, audience|
      enabled_channels(notification).each do |channel_key|
        deliver("#{notification.title} to #{audience}", appointment) do
          queue_message(notification, channel_key, user, audience,
                        appointment, service, provider, customer, reason)
        end
      end
    end
  end

  def enabled_channels(notification)
    Array(notification.channels) & Messaging.enabled_channel_keys
  end

  # [user, audience] pairs. The admins audience keeps EA's fan-out: every admin
  # plus the assistants the provider is assigned to.
  def recipients(notification, provider, customer)
    pairs = []
    pairs << [ customer, "customer" ] if customer && notification.audience?(:customer) && contactable?(customer)
    pairs << [ provider, "provider" ] if provider && notification.audience?(:provider)
    if notification.audience?(:admins)
      User.admins.each { |admin| pairs << [ admin, "admins" ] }
      assistants_for(provider).each { |assistant| pairs << [ assistant, "admins" ] }
    end
    pairs
  end

  # Customers marked do not contact get no notifications on any channel.
  def contactable?(customer)
    !customer.do_not_contact?
  end

  def assistants_for(provider)
    return [] unless provider

    User.assistants.includes(:providers).select do |assistant|
      assistant.providers.map(&:id).include?(provider.id)
    end
  end

  def queue_message(notification, channel_key, user, audience, appointment, service, provider, customer, reason)
    link_path = audience == "customer" ? "/booking/reschedule/#{appointment.booking_hash}"
                                       : "/calendar/reschedule/#{appointment.booking_hash}"
    context = Messaging::Template.appointment_context(
      appointment: appointment, service: service, provider: provider, customer: customer,
      recipient_timezone: user.effective_timezone, reason: reason, link_path: link_path
    )
    queue_for(notification, Messaging.channel(channel_key), user, audience, context, appointment: appointment)
  end

  # Renders the template for the channel and queues the Message row: email gets
  # the short text as subject and the long text as body, SMS the short text.
  def queue_for(notification, adapter, user, audience, context, appointment: nil, customer_id: nil)
    address = adapter.address_for(user)
    return if address.blank?

    bullets = adapter.key == "email"
    short = Messaging::Template.render(notification.short_text, context, bullets: bullets)
    long = Messaging::Template.render(notification.long_text, context, bullets: bullets)

    if adapter.supports_long_text?
      subject = short.presence ||
                Messaging::Template.render(Messaging.email_subject_template, context)
      body = long.presence || short
    else
      subject = nil
      body = short.presence || long
    end
    return if body.blank?

    body = vary(body) if adapter.key != "email" && Setting.get("messages_sms_variation") == "1"

    message = Message.create!(
      direction: "outgoing", channel: adapter.key, audience: audience, to_address: address,
      customer_id: audience == "customer" ? user.id : customer_id,
      appointment_id: appointment&.id, notification_id: notification.id,
      subject: subject, body: body, status: "queued"
    )
    MessageDeliveryJob.perform_later(message.id)
  end

  # A short code on the end of an SMS so no two texts are identical.
  def vary(body)
    "#{body} [#{SecureRandom.alphanumeric(4).upcase}]"
  end

  def deliver(context, appointment)
    yield
  rescue StandardError => e
    Rails.logger.error("Notifications - #{context} failed for appointment #{appointment&.id}: #{e.message}")
  end
end
