defmodule PremiereEcoute.Sessions.Scores.PollPipelineFreeTest do
  use PremiereEcoute.DataCase, async: false

  alias PremiereEcoute.Events.Chat.PollStarted
  alias PremiereEcoute.Events.Chat.PollUpdated
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Scores.Poll

  @pipeline PremiereEcoute.Sessions.Scores.PollPipeline

  setup do
    start_supervised(@pipeline)

    user = user_fixture(%{twitch: %{user_id: "free-1234"}})
    {:ok, session} = ListeningSession.create(%{user_id: user.id, source: :free, status: :active})

    {:ok, %{session: session, broadcaster_id: "free-1234"}}
  end

  test "stores a poll whose track_id is a single id with no album track", %{
    session: session,
    broadcaster_id: broadcaster_id
  } do
    # A singles.id that matches no album_tracks row
    single_id = 987_654

    PremiereEcouteCore.Cache.put(
      :sessions,
      broadcaster_id,
      %{id: session.id, current_track_id: single_id, vote_options: ["A", "B"]}
    )

    PremiereEcouteCore.publish(@pipeline, %PollStarted{
      id: "free-poll-1",
      title: "Rate it",
      broadcaster_id: broadcaster_id,
      votes: %{"A" => 0, "B" => 0}
    })

    :timer.sleep(150)

    assert [%Poll{poll_id: "free-poll-1", track_id: ^single_id, total_votes: 0}] =
             Poll.all(where: [session_id: session.id])

    PremiereEcouteCore.publish(@pipeline, %PollUpdated{id: "free-poll-1", votes: %{"A" => 3, "B" => 2}})

    :timer.sleep(150)

    assert [%Poll{poll_id: "free-poll-1", total_votes: 5, votes: %{"A" => 3, "B" => 2}}] =
             Poll.all(where: [session_id: session.id])
  end
end
