module Messaging
  # A delivery report returned to the shop's mailbox when an email could not
  # be delivered: the address it could not reach and the receiving server's
  # reason. Read from the machine delivery-status part when there is one,
  # else from the report's text.
  class Bounce
    EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/
    SENDER = /mailer-daemon|postmaster/i

    attr_reader :address, :reason

    def initialize(address, reason)
      @address = address
      @reason = reason
    end

    # The report in a mail, or nil when the mail is not one. text is the
    # mail's plain text, used when there is no delivery-status part.
    def self.from(mail, text)
      return nil unless mail.mime_type == "multipart/report" || mail.from.to_a.any? { |from| from.match?(SENDER) }

      status = mail.parts.find { |part| part.mime_type == "message/delivery-status" }&.decoded.to_s
      address = status[/^(?:Final|Original)-Recipient:\s*[^;]*;\s*(#{EMAIL})/i, 1] || address_in(text, mail.to.to_a)
      return nil unless address

      new(address, status[/^Diagnostic-Code:\s*[^;]*;\s*(.+)$/i, 1]&.strip)
    end

    # The first address named after "recipients:" in the text, else the first
    # address in it that is not the shop's own.
    def self.address_in(text, own)
      after = text.to_s.split(/recipients?:/i, 2).last.to_s
      after.scan(EMAIL).find { |address| own.none? { |mine| mine.casecmp?(address) } }
    end
  end
end
