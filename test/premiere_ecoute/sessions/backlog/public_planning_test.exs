defmodule PremiereEcoute.Sessions.PublicPlanningTest do
  @moduledoc false

  use PremiereEcoute.DataCase, async: false

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Services.PlanningCalendar
  alias PremiereEcoute.Sessions.ListeningSession

  setup do
    user = user_fixture(%{role: :streamer, username: "planner"})
    {:ok, user: user, today: Date.utc_today()}
  end

  defp add(user, name, date) do
    {:ok, pick} = Backlog.add_entry(user.id, %{album_id: "id-#{name}", name: name, artist: "Artist"})
    if date, do: {:ok, _} = Backlog.plan_entry(user.id, pick.id, date)
    pick
  end

  defp session(user, pick, attrs) do
    {:ok, album} = Album.create(album_fixture(%{provider_ids: %{spotify: pick.album_id}}))
    session = session_fixture(Map.merge(%{user_id: user.id, album_id: album.id}, attrs))
    :ok = Backlog.link_session(ListeningSession.preload(session))
  end

  defp names(user), do: user |> Backlog.public_planning() |> Enum.map(& &1.name)

  describe "publish_planning/2" do
    test "a planning is private until its streamer publishes it", %{user: user} do
      refute Backlog.planning_public?(user)

      {:ok, user} = Backlog.publish_planning(user, true)
      assert Backlog.planning_public?(Accounts.get_user!(user.id))

      {:ok, user} = Backlog.publish_planning(user, false)
      refute Backlog.planning_public?(Accounts.get_user!(user.id))
    end

    test "leaves the submissions of viewers as they are", %{user: user} do
      {:ok, user} = Backlog.open_submissions(user, false)
      {:ok, user} = Backlog.publish_planning(user, true)
      refute Backlog.submissions_open?(user)

      {:ok, user} = Backlog.open_submissions(user, true)
      assert Backlog.planning_public?(user)
    end

    test "tells the open pages", %{user: user} do
      Backlog.subscribe(user.id)
      {:ok, _user} = Backlog.publish_planning(user, true)
      assert_receive :backlog_changed
    end
  end

  describe "public_planning/1" do
    test "has the albums on a day, in the order of the days", %{user: user, today: today} do
      add(user, "Later", Date.add(today, 9))
      add(user, "Today", today)
      add(user, "Also today", today)
      add(user, "Not planned", nil)
      add(user_fixture(), "Of someone else", today)

      assert names(user) == ["Today", "Also today", "Later"]
    end

    test "has what was listened to, not what was missed", %{user: user, today: today} do
      add(user, "Missed", Date.add(today, -2))
      session(user, add(user, "Done", nil), %{status: :stopped, started_at: ~U[2026-11-12 20:00:00Z]})

      assert names(user) == ["Done"]
    end

    test "leaves out the private sessions", %{user: user, today: today} do
      session(user, add(user, "Secret", nil), %{status: :stopped, visibility: :private, started_at: ~U[2026-11-12 20:00:00Z]})
      session(user, add(user, "Surprise", today), %{status: :preparing, visibility: :private})

      assert names(user) == []
    end
  end

  describe "PlanningCalendar.render/3" do
    defp calendar(entries), do: PlanningCalendar.render("planner", entries, "https://example.com/planning")

    defp entry(attrs) do
      struct(
        %Entry{id: 7, name: "Discovery", artist: "Daft Punk", planned_on: ~D[2027-05-31], updated_at: ~U[2027-01-01 10:00:00Z]},
        attrs
      )
    end

    test "has an event for the whole day of each album" do
      text = calendar([{~D[2027-05-31], entry(%{})}])

      assert String.starts_with?(text, "BEGIN:VCALENDAR\r\nVERSION:2.0\r\n")
      assert String.ends_with?(text, "END:VEVENT\r\nEND:VCALENDAR\r\n")
      assert text =~ "DTSTAMP:20270101T100000Z\r\n"
      assert text =~ "DTSTART;VALUE=DATE:20270531\r\nDTEND;VALUE=DATE:20270601\r\n"
      assert text =~ "SUMMARY:Daft Punk - Discovery\r\n"
      assert text =~ "URL:https://example.com/planning\r\n"
    end

    test "has the artist alone when the album has no title yet" do
      assert calendar([{~D[2027-05-31], entry(%{name: nil})}]) =~ "SUMMARY:Daft Punk\r\n"
    end

    test "escapes what has a meaning in the format, new lines included" do
      text = calendar([{~D[2027-05-31], entry(%{artist: "Tyler, The Creator", name: "A;B\\C\r\nATTENDEE:x"})}])
      assert text =~ "SUMMARY:Tyler\\, The Creator - A\\;B\\\\C\\nATTENDEE:x\r\n"
    end

    test "folds the lines over 75 bytes without cutting a letter" do
      title = String.duplicate("é", 120)
      text = calendar([{~D[2027-05-31], entry(%{name: title})}])

      assert text |> String.split("\r\n") |> Enum.all?(&(byte_size(&1) <= 75 and String.valid?(&1)))
      assert String.replace(text, "\r\n ", "") =~ "SUMMARY:Daft Punk - #{title}\r\n"
    end
  end
end
