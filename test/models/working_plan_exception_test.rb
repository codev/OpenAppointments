require "test_helper"

class WorkingPlanExceptionTest < ActiveSupport::TestCase
  test "covering scope matches date range inclusively" do
    exception = WorkingPlanException.create!(
      start_date: Date.new(2026, 7, 21), end_date: Date.new(2026, 7, 23),
      start_time: "10:00", end_time: "14:00", provider: users(:zane)
    )
    assert_includes WorkingPlanException.covering(Date.new(2026, 7, 21)), exception
    assert_includes WorkingPlanException.covering(Date.new(2026, 7, 23)), exception
    assert_empty WorkingPlanException.covering(Date.new(2026, 7, 24))
  end

  test "a working day inside a week off wins, even on the first day" do
    provider = users(:zane)
    WorkingPlanException.create!(start_date: Date.new(2026, 7, 20), end_date: Date.new(2026, 7, 26), provider: provider)
    WorkingPlanException.create!(start_date: Date.new(2026, 7, 22), end_date: Date.new(2026, 7, 22),
                                 start_time: "10:00", end_time: "14:00", provider: provider)
    WorkingPlanException.create!(start_date: Date.new(2026, 7, 20), end_date: Date.new(2026, 7, 20),
                                 start_time: "09:00", end_time: "12:00", provider: provider)

    expanded = WorkingPlanException.expanded_for(provider.id)
    assert_equal "10:00", expanded["2026-07-22"]["start"]
    assert_equal "09:00", expanded["2026-07-20"]["start"]
    assert_nil expanded["2026-07-21"]
  end

  test "day_off? when times blank" do
    exception = WorkingPlanException.new(start_date: Date.today, end_date: Date.today)
    assert exception.day_off?
    exception.start_time = "09:00"
    exception.end_time = "17:00"
    assert_not exception.day_off?
  end

  test "break_list parses JSON breaks" do
    exception = WorkingPlanException.new(breaks: '[{"start":"12:00","end":"12:30"}]')
    assert_equal [ { "start" => "12:00", "end" => "12:30" } ], exception.break_list
    assert_equal [], WorkingPlanException.new.break_list
  end

  # The forms post breaks as a hash keyed by position; they are stored as a JSON array.
  test "breaks keyed by position are stored and read as a list" do
    exception = WorkingPlanException.new(breaks: { "0" => { "start" => "12:00", "end" => "12:30" }, "1" => { "start" => "15:00", "end" => "15:15" } })
    assert_equal '[{"start":"12:00","end":"12:30"},{"start":"15:00","end":"15:15"}]', exception.breaks
    assert_equal [ { "start" => "12:00", "end" => "12:30" }, { "start" => "15:00", "end" => "15:15" } ], exception.break_list

    exception = WorkingPlanException.new(breaks: [ { "start" => "12:00", "end" => "12:30" } ])
    assert_equal '[{"start":"12:00","end":"12:30"}]', exception.breaks
    assert_equal [], WorkingPlanException.new(breaks: nil).break_list
    assert_equal [], WorkingPlanException.new(breaks: "").break_list

    stored = WorkingPlanException.new
    stored[:breaks] = '{"0":{"start":"12:30","end":"13:30"}}'
    assert_equal [ { "start" => "12:30", "end" => "13:30" } ], stored.break_list
  end
end
