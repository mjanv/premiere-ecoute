defmodule PremiereEcoute.Sessions.Scores.SmashPassSessionTest do
  use PremiereEcoute.DataCase, async: false

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Events.Chat.MessageSent
  alias PremiereEcoute.Events.Chat.PollUpdated
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Scores.Poll
  alias PremiereEcoute.Sessions.Scores.Vote
  alias PremiereEcouteCore.Cache

  @message_pipeline PremiereEcoute.Sessions.Scores.MessagePipeline
  @poll_pipeline PremiereEcoute.Sessions.Scores.PollPipeline

  setup do
    start_supervised(@message_pipeline)
    start_supervised(@poll_pipeline)

    user = user_fixture(%{twitch: %{user_id: "1234"}})
    {:ok, album} = Album.create(album_fixture())

    {:ok, session} =
      ListeningSession.create(%{
        user_id: user.id,
        album_id: album.id,
        status: :active,
        vote_options: ["smash", "pass"]
      })

    {:ok, session} = ListeningSession.next_track(session)
    PremiereEcoute.PubSub.subscribe("session:#{session.id}")

    {:ok, %{session: session}}
  end

  test "chat votes broadcast a text summary", %{session: session} do
    Cache.put(:sessions, "1234", Map.take(session, [:id, :vote_options, :current_track_id]))

    for {value, i} <- Enum.with_index(["smash", "smash", "pass"]) do
      PremiereEcouteCore.publish(@message_pipeline, %MessageSent{
        broadcaster_id: "1234",
        user_id: "viewer#{i}",
        message: value,
        is_streamer: false
      })
    end

    track_id = session.current_track.id
    assert_receive {:session_summary, %{track_id: ^track_id, viewer_score: "smash"}}, 3_000
    assert length(Vote.all(where: [session_id: session.id])) == 3
  end

  test "poll updates broadcast a text summary", %{session: session} do
    {:ok, _} =
      Poll.create(%Poll{
        poll_id: "poll-sp",
        session_id: session.id,
        track_id: session.current_track.id,
        title: "Smash or pass?",
        total_votes: 0,
        votes: %{"smash" => 0, "pass" => 0}
      })

    PremiereEcouteCore.publish(@poll_pipeline, %PollUpdated{id: "poll-sp", votes: %{"smash" => 2, "pass" => 7}})

    track_id = session.current_track.id
    assert_receive {:session_summary, %{track_id: ^track_id, viewer_score: "pass"}}, 3_000
  end

  describe "Vote.get_vote_message/3" do
    test "returns the most frequent choice for text options", %{session: session} do
      for {track_id, value} <- [{1, "pass"}, {2, "smash"}, {3, "pass"}] do
        vote_fixture(%{viewer_id: "viewer", session_id: session.id, track_id: track_id, value: value})
      end

      assert "pass" = Vote.get_vote_message(session.id, "viewer", ["smash", "pass"])
    end

    test "returns nil without votes", %{session: session} do
      assert is_nil(Vote.get_vote_message(session.id, "nobody", ["smash", "pass"]))
    end
  end
end
