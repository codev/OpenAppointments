# {{Token}} substitution for notification texts. Tokens are matched
# case-insensitively; unknown tokens render empty. A context value may be a
# callable, resolved only when a template uses its token. An array value
# renders one item per line, bulleted when asked (email).
module Messaging
  module Template
    # Shown on the Notifications page guide; keep in sync with context builders.
    TOKENS = [
      "Company Name", "Company Link", "Customer Name", "Customer First Name",
      "Customer Email", "Customer Phone", "Provider Name", "Service Name",
      "Service Duration", "Appointment Date", "Appointment Time",
      "Appointment End Time", "Appointment Status", "Appointment Link",
      "Cancellation Reason", "Repeats", "Next Appointment", "User Name",
      "Customer Message Link", "Booking Link", "Unsubscribe Link",
      "Customer Extra Questions", "New Answers", "Customer Notes", "Appointment Notes",
      "Payment Method", "Payment Status", "Payment Instructions"
    ].freeze

    TOKEN_PATTERN = /\{\{\s*([^{}]+?)\s*\}\}/

    module_function

    def render(text, context, bullets: false)
      normalized = context.transform_keys { |key| key.to_s.downcase }
      text.to_s.gsub(TOKEN_PATTERN) do
        value = normalized[Regexp.last_match(1).downcase]
        value = value.call if value.respond_to?(:call)
        next value.to_s unless value.is_a?(Array)

        value.map { |line| bullets ? "- #{line}" : line }.join("\n")
      end
    end

    # Tokens in the texts that are not in TOKENS, once each, as first written.
    def unknown_tokens(*texts)
      known = TOKENS.map(&:downcase)
      texts.join("\n").scan(TOKEN_PATTERN).flatten
           .reject { |token| known.include?(token.downcase) }
           .uniq(&:downcase)
    end

    def base_context
      {
        "Company Name" => Setting.get("company_name", ""),
        "Company Link" => Setting.get("company_link", "")
      }
    end

    # Tokens for an incoming customer message: the customer and a login link to
    # the messages panel of their record.
    def customer_message_context(customer:)
      base_context.merge(
        "Customer Name" => customer.name.to_s,
        "Customer First Name" => customer.name.to_s.split(" ").first.to_s,
        "Customer Email" => customer.email.to_s,
        "Customer Phone" => sms_address(customer).to_s,
        "Customer Message Link" => "#{base_url}/customers/#{customer.id}/messages",
        "Customer Notes" => customer.notes.to_s,
        "Customer Extra Questions" => -> { extra_questions(customer) }
      )
    end

    # Tokens for a waiting list notice. A freed slot carries its provider and
    # start (provider wall clock); the booking link opens the wizard on it.
    def waitlist_context(entry:, provider: nil, start_at: nil)
      service = entry.service
      link = "#{base_url}/booking?service=#{service.booking_slug}"
      link += "&provider=#{provider.booking_slug}" if provider
      link += "&date=#{start_at.strftime('%Y-%m-%d')}&time=#{start_at.strftime('%H:%M')}&step=time" if start_at
      base_context.merge(
        "Customer Name" => entry.name.to_s,
        "Customer First Name" => entry.name.to_s.split(" ").first.to_s,
        "Customer Email" => entry.email.to_s,
        "Customer Phone" => sms_address(entry).to_s,
        "Provider Name" => provider&.name.to_s,
        "Service Name" => service.name.to_s,
        "Service Duration" => service.duration.to_s,
        "Appointment Date" => start_at ? format_date(start_at) : "",
        "Appointment Time" => start_at ? format_time(start_at) : "",
        "Booking Link" => link,
        "Unsubscribe Link" => "#{base_url}/booking/waitlist/leave/#{entry.unsubscribe_token}"
      )
    end

    # Tokens for an appointment event, with times shifted into the recipient
    # timezone (appointments store provider-local wall-clock times).
    def appointment_context(appointment:, service:, provider:, customer:, recipient_timezone: nil, reason: nil, link_path: nil)
      start_at, end_at = localized_times(appointment, provider&.effective_timezone, recipient_timezone)
      base_context.merge(
        "Customer Name" => customer&.name.to_s,
        "Customer First Name" => customer&.name.to_s.split(" ").first.to_s,
        "Customer Email" => customer&.email.to_s,
        "Customer Phone" => sms_address(customer).to_s,
        "Provider Name" => provider&.name.to_s,
        "Service Name" => service&.name.to_s,
        "Service Duration" => service&.duration.to_s,
        "Appointment Date" => start_at ? format_date(start_at) : "",
        "Appointment Time" => start_at ? format_time(start_at) : "",
        "Appointment End Time" => end_at ? format_time(end_at) : "",
        "Appointment Status" => appointment&.status.to_s,
        "Appointment Link" => link_path ? "#{base_url}#{link_path}" : "",
        "Cancellation Reason" => reason.to_s,
        "Repeats" => appointment&.series&.description.to_s,
        "Next Appointment" => next_occurrence(appointment),
        "Customer Notes" => customer&.notes.to_s,
        "Customer Extra Questions" => -> { extra_questions(customer) },
        "Appointment Notes" => appointment&.notes.to_s,
        **payment_tokens(appointment)
      )
    end

    # The method's label, Paid or Unpaid, and the method's instructions for the
    # customer; all blank for a booking without a payment method.
    def payment_tokens(appointment)
      method = Payments.find(appointment&.payment_method)
      return { "Payment Method" => "", "Payment Status" => "", "Payment Instructions" => "" } unless method

      {
        "Payment Method" => method.label,
        "Payment Status" => I18n.t("ea.#{appointment.payment_status}"),
        "Payment Instructions" => method.instructions.to_s
      }
    end

    # "Question: answer" for each shown extra question the customer answered.
    def extra_questions(customer)
      return [] unless customer

      answer_lines(shown_questions.to_h { |attribute, _label| [ attribute, customer.public_send(attribute) ] })
    end

    # "Question: answer" for each of the given answers ({"custom_field_2" =>
    # "text"}) to a shown extra question, blank answers left out.
    def answer_lines(answers)
      shown_questions.filter_map do |attribute, label|
        answer = answers[attribute].to_s.strip
        "#{label}: #{answer}" if answer.present?
      end
    end

    def shown_questions = CustomerColumns.custom_fields(->(key) { I18n.t("ea.#{key}") })

    # The series occurrence after this one, formatted, or blank.
    def next_occurrence(appointment)
      series = appointment&.series
      return "" unless series && appointment.occurrence_at

      date = series.appointments.active.where("occurrence_at > ?", appointment.occurrence_at).minimum(:occurrence_at)
      date ? format_date(series.starts_at(date)) : ""
    end

    def sms_address(user)
      return nil unless user

      e164(user.mobile_number.presence || user.phone_number.presence)
    end

    # SMS providers require E.164. Numbers typed into the booking form arrive
    # in local format (leading 0, or without it when a phone's keypad or a
    # spreadsheet dropped the 0); the default country code setting converts
    # them, the 10to8 import already normalised to +44. Digits that start with
    # the country code and are long enough to be international only lack the +.
    def e164(number)
      return nil if number.blank?

      digits = number.gsub(/[\s\-().]/, "")
      return digits if digits.start_with?("+")
      return "+#{digits[2..]}" if digits.start_with?("00")
      return "#{default_country_code}#{digits[1..]}" if digits.match?(/\A0\d{9,10}\z/)
      return "#{default_country_code}#{digits}" if digits.match?(/\A[1-9]\d{9}\z/)
      return "+#{digits}" if digits.match?(/\A\d{11,15}\z/) && digits.start_with?(default_country_code.delete("+"))

      digits
    end

    def default_country_code
      code = Setting.get("default_country_code", "+44").to_s.strip
      code.start_with?("+") ? code : "+#{code}"
    end

    def format_date(time)
      DateDisplay.format(time)
    end

    def format_time(time)
      format = MailerFormatHelper::TIME_FORMATS[Setting.get("time_format")] ||
               MailerFormatHelper::TIME_FORMATS["regular"]
      time.strftime(format).strip
    end

    # EA site_url from the mailer default_url_options.
    def base_url
      options = ActionMailer::Base.default_url_options
      port = options[:port] ? ":#{options[:port]}" : ""
      "#{options[:protocol] || 'http'}://#{options[:host]}#{port}"
    end

    def localized_times(appointment, provider_timezone, recipient_timezone)
      return [ nil, nil ] unless appointment&.start_datetime

      provider_tz = provider_timezone.presence || "UTC"
      recipient_tz = recipient_timezone.presence || provider_tz
      return [ appointment.start_datetime, appointment.end_datetime ] if recipient_tz == provider_tz

      zone = Time.find_zone!(provider_tz)
      target = Time.find_zone!(recipient_tz)
      [ appointment.start_datetime, appointment.end_datetime ].map do |value|
        value && zone.parse(value.strftime("%Y-%m-%d %H:%M:%S")).in_time_zone(target)
      end
    end
  end
end
