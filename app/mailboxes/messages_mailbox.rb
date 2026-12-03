# Turns fetched inbound email into incoming Message rows. Sender is matched to
# a customer by email (User.likely_sender when several share it); unmatched
# mail sits in the Inbox as an unknown sender (customer nil).
# A matched message notifies the customer's stylist.
# The body holds the reply text only, the source the full text as received.
# A delivery report (bounce) instead marks the email it reports on failed
# and sits on that customer's thread as a failed incoming message.
class MessagesMailbox < ApplicationMailbox
  def process
    bounce = Messaging::Bounce.from(mail, body_text)
    return record_bounce(bounce) if bounce

    from = mail.from&.first.to_s
    customer = User.likely_sender(User.customers_by_contact(email: from))

    message = Message.create!(
      direction: "incoming", channel: "email", status: "received",
      from_address: from, to_address: mail.to&.first,
      customer_id: customer&.id, subject: mail.subject,
      body: Messaging::QuotedReply.strip(body_text), source: body_text
    )
    Notifications.customer_message_received(message)
  end

  private

  # The report's address stands as the sender so the Inbox and the customer's
  # thread show who could not be reached. The subject is the bounced email's
  # when it is found, the body the server's reason when the report gives one.
  def record_bounce(bounce)
    failed = Message.latest_email_to(bounce.address)
    failed&.bounced!(bounce.reason)
    customer = failed&.customer || User.likely_sender(User.customers_by_contact(email: bounce.address))

    Message.create!(
      direction: "incoming", channel: "email", status: "failed",
      from_address: bounce.address, to_address: mail.to&.first,
      customer_id: customer&.id, subject: failed&.subject || mail.subject,
      body: bounce.reason.presence || body_text, error: bounce.reason&.truncate(255), source: body_text
    )
  end

  def body_text
    part = mail.multipart? ? (mail.text_part || mail.html_part) : mail
    text = part&.decoded.to_s
    part == mail.html_part ? ActionController::Base.helpers.strip_tags(text) : text
  rescue StandardError
    ""
  end
end
