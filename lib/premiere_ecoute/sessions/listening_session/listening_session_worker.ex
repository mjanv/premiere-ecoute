defmodule PremiereEcoute.Sessions.ListeningSessionWorker do
  @moduledoc """
  Oban worker for listening session background tasks.

  Handles scheduled tasks for opening/closing vote windows, track navigation, vote closing warnings, and promotional message sending with localized content.
  """

  use PremiereEcouteCore.Worker,
    queue: :sessions,
    max_attempts: 1,
    timeout: :timer.seconds(60),
    unique: [period: 5, keys: [:action, :session_id]]

  use Gettext, backend: PremiereEcoute.Gettext

  require Logger

  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Commands.SkipNextTrackListeningSession
  alias PremiereEcouteCore.Cache

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "send_instructions", "user_id" => user_id}}) do
    scope = Scope.for_user(User.get(user_id))

    Apis.twitch().send_chat_message(
      scope,
      Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
        gettext(
          "You can vote between 0 and 10 included and without comma. The note is a single message or at the end of a message"
        )
      end)
    )

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "create_twitch_marker", "user_id" => user_id, "description" => description}}) do
    scope = Scope.for_user(User.get(user_id))

    case Apis.twitch().create_marker(scope, description) do
      {:ok, _marker} -> :ok
      {:error, reason} -> Logger.warning("Cannot create Twitch marker for user #{user_id}: #{inspect(reason)}")
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "open_track", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         session <- ListeningSession.get(session_id),
         cache_entry <- %{id: session.id, vote_options: session.vote_options, current_track_id: session.single_id},
         {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, cache_entry),
         :ok <- PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open) do
      Apis.twitch().send_chat_message(
        scope,
        Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn -> gettext("Votes are open !") end)
      )

      :ok
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "open_clip", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         session <- ListeningSession.get(session_id),
         cache_entry <- %{id: session.id, vote_options: session.vote_options, current_track_id: session.single_id},
         {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, cache_entry),
         :ok <- PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open) do
      Apis.twitch().send_chat_message(
        scope,
        Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn -> gettext("Votes are open !") end)
      )

      :ok
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "open_album", "user_id" => user_id, "session_id" => session_id}}) do
    scope = Scope.for_user(User.get(user_id))
    session = ListeningSession.get(session_id)

    if interlude?(session.current_track, session) do
      Apis.twitch().send_chat_message(
        scope,
        Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
          gettext("Interlude — no vote for this track")
        end)
      )
    else
      with {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, Map.take(session, [:id, :vote_options, :current_track_id])),
           :ok <-
             Apis.twitch().send_chat_message(
               scope,
               Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn -> gettext("Votes are open !") end)
             ) do
        PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open)
      end
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "open_album_vote", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         session <- ListeningSession.get(session_id),
         cache_entry <- %{id: session.id, vote_options: session.vote_options, current_track_id: nil, vote_scope: :album},
         {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, cache_entry),
         :ok <-
           Apis.twitch().send_chat_message(
             scope,
             Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
               gettext("Votes are open for the whole album! One vote each, your first vote counts.")
             end)
           ) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open)
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "open_playlist", "user_id" => user_id, "session_id" => session_id}}) do
    scope = Scope.for_user(User.get(user_id))
    session = ListeningSession.get(session_id)
    first_track? = is_nil(session.current_playlist_track_id)

    if first_track? do
      welcome =
        Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
          gettext("Welcome to the premiere of %{name} by %{artist}",
            name: session.playlist.title,
            artist: session.playlist.owner_name
          )
        end)

      Apis.twitch().send_chat_message(scope, welcome)
    end

    if interlude?(session.current_playlist_track, session) do
      Apis.twitch().send_chat_message(
        scope,
        Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
          gettext("Interlude — no vote for this track")
        end)
      )
    else
      with cache_entry <- %{
             id: session.id,
             vote_options: session.vote_options,
             current_track_id: session.current_playlist_track_id
           },
           {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, cache_entry),
           :ok <-
             Apis.twitch().send_chat_message(
               scope,
               Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn -> gettext("Votes are open !") end)
             ) do
        PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open)
      end
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "votes_closing", "user_id" => user_id}}) do
    scope = Scope.for_user(User.get(user_id))

    Apis.twitch().send_chat_message(
      scope,
      Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn -> gettext("Votes close in 30 seconds !") end)
    )

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "close", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         {:ok, _} <- Cache.del(:sessions, scope.user.twitch.user_id) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_close)
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "next_track", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         {:ok, session, _} <-
           PremiereEcoute.apply(%SkipNextTrackListeningSession{source: :album, session_id: session_id, scope: scope}) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", {:next_track_started, session})
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "next_playlist_track", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         {:ok, session, _} <-
           PremiereEcoute.apply(%SkipNextTrackListeningSession{source: :playlist, session_id: session_id, scope: scope}) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", {:next_track_started, session})
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "send_promo_message", "user_id" => user_id}}) do
    scope = Scope.for_user(User.get(user_id))

    Apis.twitch().send_chat_message(
      scope,
      Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
        gettext("You can retrieve all your notes by registering to premiere-ecoute.fr using your Twitch account")
      end)
    )

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "send_session_link", "user_id" => user_id, "session_id" => session_id}}) do
    scope = Scope.for_user(User.get(user_id))
    session = ListeningSession.get(session_id)
    url = ListeningSession.viewer_url(session, scope.user.username)

    Apis.twitch().send_chat_message(
      scope,
      Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
        gettext("Check out the session summary at %{url}", url: url)
      end)
    )

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"action" => "open_free", "user_id" => user_id, "session_id" => session_id, "track_id" => track_id}
      }) do
    with scope <- Scope.for_user(User.get(user_id)),
         session <- ListeningSession.get(session_id),
         cache_entry <- %{id: session.id, vote_options: session.vote_options, current_track_id: track_id},
         {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, cache_entry),
         :ok <-
           Apis.twitch().send_chat_message(
             scope,
             Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
               gettext("Votes are open for %{name}!", name: (session.single && session.single.name) || "")
             end)
           ) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open)
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{
        args: %{"action" => "open_free_poll", "user_id" => user_id, "session_id" => session_id, "track_id" => track_id}
      }) do
    with scope <- Scope.for_user(User.get(user_id)),
         session <- ListeningSession.get(session_id),
         {:ok, %{"id" => poll_id}} <-
           Apis.twitch().create_poll(scope, %{
             title: (session.single && session.single.name) || "Vote",
             choices: session.vote_options,
             duration: 1800
           }),
         cache_entry <- %{
           id: session.id,
           vote_options: session.vote_options,
           current_track_id: track_id,
           poll_id: poll_id
         },
         {:ok, _} <- Cache.put(:sessions, scope.user.twitch.user_id, cache_entry),
         :ok <-
           Apis.twitch().send_chat_message(
             scope,
             Gettext.with_locale(Atom.to_string(scope.user.profile.language), fn ->
               gettext("Vote in the poll for %{name}!", name: (session.single && session.single.name) || "")
             end)
           ) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_open)
    end

    :ok
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => "close_poll", "user_id" => user_id, "session_id" => session_id}}) do
    with scope <- Scope.for_user(User.get(user_id)),
         {:ok, %{poll_id: poll_id}} <- Cache.get(:sessions, scope.user.twitch.user_id),
         {:ok, _} <- Apis.twitch().end_poll(scope, poll_id),
         {:ok, _} <- Cache.del(:sessions, scope.user.twitch.user_id) do
      PremiereEcoute.PubSub.broadcast("session:#{session_id}", :vote_close)
    end

    :ok
  end

  defp interlude?(nil, _session), do: false

  defp interlude?(track, session) do
    case session.options["interlude_threshold_ms"] do
      nil -> false
      threshold -> track.duration_ms < threshold
    end
  end
end
