defmodule PremiereEcoute.Sessions.Retrospective.ReportUpsertTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Retrospective.Report
  alias PremiereEcoute.Sessions.Scores.Vote

  setup do
    user = user_fixture()
    {:ok, album} = Album.create(album_fixture())
    {:ok, session} = ListeningSession.create(%{user_id: user.id, album_id: album.id})
    %{session: session, track: hd(album.tracks)}
  end

  describe "generate/2" do
    test "upserts a single report per session", %{session: session, track: track} do
      {:ok, first} = Report.generate(session)

      Vote.create(%Vote{viewer_id: "v1", session_id: session.id, track_id: track.id, value: "8", is_streamer: false})

      {:ok, second} = Report.generate(session)

      assert first.id == second.id
      assert second.session_summary.unique_votes == 1
      assert Repo.aggregate(Report, :count) == 1
    end

    test "does not preload votes unless asked", %{session: session} do
      assert {:ok, %Report{votes: %Ecto.Association.NotLoaded{}}} = Report.generate(session)
      assert {:ok, %Report{votes: []}} = Report.generate(session, preload: true)
    end
  end

  describe "fetch_or_generate/1" do
    test "generates when missing and reads the stored report afterwards", %{session: session} do
      assert {:ok, %Report{id: id}} = Report.fetch_or_generate(session)

      Repo.update_all(Report, set: [updated_at: ~N[2000-01-01 00:00:00]])

      assert {:ok, %Report{id: ^id, updated_at: ~N[2000-01-01 00:00:00], votes: []}} =
               Report.fetch_or_generate(session)
    end
  end
end
