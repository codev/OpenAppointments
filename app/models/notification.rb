# A notification template managed on Messages > Notifications. audiences and
# channels are JSON string arrays.
class Notification < ApplicationRecord
  # Dropdown order; coming_up stays on top. customer_message fires when an
  # incoming message from a known customer arrives; extra_question_answered
  # when a booking fills in a new answer to an extra question; the waitlist
  # events go to waiting list signups, not to the audiences.
  EVENTS = %w[coming_up created created_or_updated updated cancelled missed customer_message
              extra_question_answered waitlist_slot_freed waitlist_daily].freeze
  QUESTION_NUMBERS = %w[1 2 3 4 5].freeze
  AUDIENCES = %w[customer provider admins].freeze
  LEAD_MODES = %w[before day_at].freeze
  # Cancelled templates: every cancellation, only those made before the late
  # cancellation window closes (in time), or only those made inside it (too late).
  CANCELLATION_SCOPES = %w[all in_time late].freeze

  # Which template events fire for a concrete trigger.
  TRIGGER_EVENTS = {
    created: %w[created created_or_updated],
    updated: %w[updated created_or_updated],
    cancelled: %w[cancelled],
    missed: %w[missed],
    customer_message: %w[customer_message],
    extra_question_answered: %w[extra_question_answered],
    waitlist_slot_freed: %w[waitlist_slot_freed],
    waitlist_daily: %w[waitlist_daily]
  }.freeze

  serialize :audiences, coder: JSON
  serialize :channels, coder: JSON
  serialize :question_fields, coder: JSON

  validates :title, presence: true
  validates :event, inclusion: { in: EVENTS }
  validates :lead_mode, inclusion: { in: LEAD_MODES }
  validates :cancellation_scope, inclusion: { in: CANCELLATION_SCOPES }
  validates :lead_days, numericality: { greater_than_or_equal_to: 0 }
  validates :lead_hours, numericality: { greater_than_or_equal_to: 0 }
  validates :min_answer_length, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :send_time, format: { with: /\A\d{2}:\d{2}\z/ }

  scope :coming_up, -> { where(event: "coming_up") }

  # Whether a cancelled template applies to this appointment, by how close to
  # the start it was cancelled relative to the late cancellation window.
  def applies_to_cancellation?(appointment, now = Time.current)
    return true if cancellation_scope == "all" || appointment&.start_datetime.nil?

    late = appointment.status_kind == "late_cancel" || BookingWindows.late?(appointment, now)
    cancellation_scope == "in_time" ? !late : late
  end

  def self.for_trigger(trigger)
    where(event: TRIGGER_EVENTS.fetch(trigger))
  end

  # Tokens in the texts that render blank because we do not know them.
  def unknown_tokens
    Messaging::Template.unknown_tokens(short_text, long_text)
  end

  # The extra questions this template sends for: all of them until some are chosen.
  def question_numbers
    question_fields.nil? ? QUESTION_NUMBERS : Array(question_fields).map(&:to_s) & QUESTION_NUMBERS
  end

  # Of the new answers ({"custom_field_2" => "text"}), those to a ticked
  # question that are long enough to send.
  def answers_to_send(answers)
    answers.select do |attribute, answer|
      question_numbers.include?(attribute.to_s.delete_prefix("custom_field_")) &&
        answer.to_s.strip.length >= [ min_answer_length.to_i, 1 ].max
    end
  end

  def audience?(audience)
    Array(audiences).include?(audience.to_s)
  end

  def channel?(channel)
    Array(channels).include?(channel.to_s)
  end
end
