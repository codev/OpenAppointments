require "test_helper"

# A bounce (an email the receiving server refused) shows in the Inbox and on
# the customer's messages tab as a failed row naming the address.
class InboxBounceTest < ActionDispatch::IntegrationTest
  def login_admin
    post "/login/validate", params: { username: "administrator", password: "administrator1" }
  end

  def bounce(customer:, address: customer&.email || "nobody@example.org")
    Message.create!(direction: "incoming", channel: "email", status: "failed", from_address: address,
                    customer_id: customer&.id, subject: "Your appointment is confirmed",
                    body: "550 5.1.1 No such user", error: "550 5.1.1 No such user")
  end

  test "the inbox shows a bounce as a red row naming the address, linked to the customer" do
    message = bounce(customer: users(:jx))
    login_admin
    get "/inbox"
    assert_select "#inbox-message-#{message.id} .bubble-row.failed" do
      assert_select ".bubble-subject:first-of-type", text: "Could not deliver to #{users(:jx).email}"
      assert_select ".bubble-subject", text: "Your appointment is confirmed"
      assert_select ".bubble-body", text: "550 5.1.1 No such user"
      assert_select ".bubble-who a[href='/customers/#{users(:jx).id}/messages']", text: users(:jx).name
      assert_select ".bubble-when", text: /Failed - Email/
    end
  end

  test "a bounce nobody matches keeps Unknown sender and Delete" do
    message = bounce(customer: nil)
    login_admin
    get "/inbox"
    assert_select "#inbox-message-#{message.id} .bubble-row.failed.unknown" do
      assert_select ".bubble-subject:first-of-type", text: "Could not deliver to nobody@example.org"
      assert_select ".bubble-who", text: /Unknown sender/
      assert_select "form[action='/messages/#{message.id}'] button[title='Delete']"
    end
  end

  test "the customer's messages tab marks a bounce so the page can show the address line" do
    bounce(customer: users(:jx))
    login_admin
    post "/customer_messages/find", params: { customer_id: users(:jx).id }
    row = response.parsed_body["messages"].sole
    assert_equal true, row["bounced"]
    assert_equal "failed", row["status"]
    assert_equal users(:jx).email, row["from_address"]
  end
end
