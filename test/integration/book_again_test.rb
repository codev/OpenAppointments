require "test_helper"

# Book again opens the appointment dialog for a new booking copied from an
# existing one: same client, service, stylist, length and notes, no date.
class BookAgainTest < ActionDispatch::IntegrationTest
  setup do
    @source = appointments(:upcoming)
    @source.update!(notes: "Fringe a touch shorter")
  end

  test "the new form is filled from the source appointment with the date left empty" do
    post "/login/validate", params: { username: "administrator", password: "administrator1" }
    get "/appointments/new", params: { from: @source.id }
    assert_response :success
    assert_select "#select-service option[selected][value=?]", @source.id_services.to_s
    assert_select "#select-provider option[selected][value=?]", @source.id_users_provider.to_s
    assert_select "#customer-id[value=?]", @source.id_users_customer.to_s
    assert_select "#name[value=?]", "JX"
    assert_select "#appointment-duration[value=?]", "30"
    assert_select "#appointment-notes", text: "Fringe a touch shorter"
    assert_select "#start-datetime[value='']"
    assert_select "#save-appointment"
  end

  test "with a start the copy is placed at that slot and keeps the source length" do
    post "/login/validate", params: { username: "administrator", password: "administrator1" }
    get "/appointments/new", params: { from: @source.id, start: "2026-07-21 10:00:00" }
    assert_response :success
    assert_select "#start-datetime[value*=?]", "21/07/2026"
    assert_select "#appointment-duration[value=?]", "30"
    assert_select "#name[value=?]", "JX"
  end

  test "a stylist cannot copy another stylist's appointment" do
    other = User.create!(name: "Nico", email: "nico@example.org", role: Role.find_by!(slug: Role::PROVIDER))
    @source.update_columns(id_users_provider: other.id)
    post "/login/validate", params: { username: "janedoe", password: "janedoe1" }
    get "/appointments/new", params: { from: @source.id }
    assert_response :forbidden
  end
end
