require "test_helper"

class MessagesMailboxTest < ActionMailbox::TestCase
  test "inbound email from a customer becomes a message on their thread" do
    receive_inbound_email_from_mail(
      from: users(:jx).email, to: "shop@example.org",
      subject: "Running late", body: "Be there in 10"
    )
    message = Message.incoming.sole
    assert_equal users(:jx).id, message.customer_id
    assert_equal "Running late", message.subject
    assert_includes message.body, "Be there in 10"
    assert_nil message.read_at
  end

  test "the quoted reply is stripped from the body and the full text kept as the source" do
    body = "Thanks, see you Wednesday.\n\nOn Tue, 2 Sep 2026 at 17:10, Open Out <shop@example.org> wrote:\n> Your appointment is confirmed.\n"
    receive_inbound_email_from_mail(from: users(:jx).email, to: "shop@example.org", subject: "Re: Confirmed", body: body)
    message = Message.incoming.sole
    assert_equal "Thanks, see you Wednesday.", message.body
    assert_includes message.source, "> Your appointment is confirmed."
  end

  test "inbound email from an unknown sender is stored with no customer" do
    receive_inbound_email_from_mail(
      from: "stranger@example.org", to: "shop@example.org",
      subject: "Hi", body: "Do you cut hair?"
    )
    assert_nil Message.incoming.sole.customer_id
    assert_equal 1, Message.unread.unknown_sender.count
  end

  test "a customer's email fires the customer message notification" do
    Notification.create!(title: "Customer Message Received", event: "customer_message", audiences: %w[provider],
                         channels: %w[email], short_text: "New message from {{Customer Name}}")
    Appointment.create!(start_datetime: 2.days.from_now, end_datetime: 2.days.from_now + 30.minutes,
                        provider: users(:zane), customer: users(:jx), service: services(:haircut), status: "Booked")
    receive_inbound_email_from_mail(from: users(:jx).email, to: "shop@example.org", subject: "Hi", body: "Late")
    assert_equal [ users(:zane).email ], Message.outgoing.pluck(:to_address)

    receive_inbound_email_from_mail(from: "stranger@example.org", to: "shop@example.org", subject: "Hi", body: "?")
    assert_equal 1, Message.outgoing.count
  end

  test "mail from an email two customers share goes to the one with the next appointment" do
    partner = User.create!(name: "Partner", email: users(:jx).email.upcase, role: roles(:customer))
    Appointment.create!(start_datetime: 2.days.from_now, end_datetime: 2.days.from_now + 30.minutes,
                        provider: users(:zane), customer: partner, service: services(:haircut), status: "Booked")
    receive_inbound_email_from_mail(from: users(:jx).email, to: "shop@example.org", subject: "Hi", body: "Late")
    assert_equal partner.id, Message.incoming.sole.customer_id
  end
  BOUNCE_SUBJECT = "Delivery Status Notification (Failure)".freeze

  # An Amazon SES style delivery report: the human text, the machine
  # delivery-status part and the returned headers.
  def bounce_source(address, reason: "550 5.1.1 No such user")
    <<~MAIL
      From: MAILER-DAEMON@amazonses.com
      To: shop@example.org
      Subject: #{BOUNCE_SUBJECT}
      Content-Type: multipart/report; report-type=delivery-status; boundary="report"

      --report
      Content-Type: text/plain; charset=us-ascii

      An error occurred while trying to deliver the mail to the following recipients:
      #{address}

      --report
      Content-Type: message/delivery-status

      Reporting-MTA: dns; a8-50.smtp-out.amazonses.com

      Final-Recipient: rfc822; #{address}
      Action: failed
      Status: 5.1.1
      Remote-MTA: dns; mx.example.org
      Diagnostic-Code: smtp; #{reason}

      --report
      Content-Type: message/rfc822

      From: Open Out <shop@example.org>
      To: #{address}
      Subject: Your appointment is confirmed

      --report--
    MAIL
  end

  def sent_confirmation(address)
    Message.create!(direction: "outgoing", channel: "email", status: "sent", to_address: address,
                    subject: "Your appointment is confirmed", body: "See you then", audience: "customer",
                    customer_id: User.customers_by_contact(email: address).first&.id)
  end

  test "a bounce marks the sent email failed and lands on the customer's thread as a failed message" do
    Notification.create!(title: "Customer Message Received", event: "customer_message", audiences: %w[provider],
                         channels: %w[email], short_text: "New message from {{Customer Name}}")
    Appointment.create!(start_datetime: 2.days.from_now, end_datetime: 2.days.from_now + 30.minutes,
                        provider: users(:zane), customer: users(:jx), service: services(:haircut), status: "Booked")
    confirmation = sent_confirmation(users(:jx).email)

    receive_inbound_email_from_source(bounce_source(users(:jx).email))

    assert_equal "failed", confirmation.reload.status
    assert_equal "Bounced: 550 5.1.1 No such user", confirmation.error
    bounce = Message.incoming.sole
    assert bounce.bounced?
    assert_equal "failed", bounce.status
    assert_equal users(:jx).id, bounce.customer_id
    assert_equal users(:jx).email, bounce.from_address
    assert_equal "Your appointment is confirmed", bounce.subject, "the bounced email's subject, not the report's"
    assert_equal "550 5.1.1 No such user", bounce.body
    assert_includes bounce.source, "following recipients"
    assert_nil bounce.read_at
    assert_equal 1, Message.outgoing.count, "a bounce does not notify the stylist"
  end

  test "a bounce for an address no customer uses stays an unknown sender" do
    receive_inbound_email_from_source(bounce_source("nobody@example.org"))
    bounce = Message.incoming.sole
    assert bounce.bounced?
    assert_nil bounce.customer_id
    assert_equal "nobody@example.org", bounce.from_address
    assert_equal BOUNCE_SUBJECT, bounce.subject
    assert_equal 1, Message.unread.unknown_sender.count
  end

  test "a bounce with no sent email to match still finds the customer by the address" do
    receive_inbound_email_from_source(bounce_source(users(:jx).email.upcase))
    bounce = Message.incoming.sole
    assert_equal users(:jx).id, bounce.customer_id
    assert_equal BOUNCE_SUBJECT, bounce.subject
  end

  test "a plain text bounce without a delivery status part still names the address" do
    confirmation = sent_confirmation(users(:jx).email)
    receive_inbound_email_from_mail(
      from: "MAILER-DAEMON@example.net", to: "shop@example.org", subject: "Undelivered Mail Returned to Sender",
      body: "I'm sorry to have to inform you that your message could not be delivered to the following recipients:\n<#{users(:jx).email}>: host mx.example.org said: 550 unknown user\n"
    )
    bounce = Message.incoming.sole
    assert bounce.bounced?
    assert_equal users(:jx).email, bounce.from_address
    assert_equal users(:jx).id, bounce.customer_id
    assert_includes bounce.body, "550 unknown user", "with no diagnostic code the report text is the body"
    assert_equal "failed", confirmation.reload.status
    assert_equal "Bounced", confirmation.error
  end

  test "an older failed email is left alone and only the latest sent one is marked" do
    older = sent_confirmation(users(:jx).email)
    older.update!(status: "failed", error: "SMTP timeout", created_at: 2.days.ago)
    latest = sent_confirmation(users(:jx).email)
    receive_inbound_email_from_source(bounce_source(users(:jx).email))
    assert_equal "SMTP timeout", older.reload.error
    assert_equal "Bounced: 550 5.1.1 No such user", latest.reload.error
  end
end
