defmodule PremiereEcoute.Accounts.Services.AccountCompliance do
  @moduledoc """
  Account compliance service.

  Handles GDPR compliance including exporting user data with anonymization, deleting accounts with cascading cleanup of tokens/follows/votes/sessions, and publishing compliance events.
  """

  import Ecto.Query

  require Logger

  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Accounts.User.Follow
  alias PremiereEcoute.Accounts.User.Token
  alias PremiereEcoute.Events.AccountDeleted
  alias PremiereEcoute.Events.PersonalDataRequested
  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Podcasts
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Scores.Vote
  alias PremiereEcoute.Wrapped.Draft

  @doc """
  Exports user data for GDPR compliance as JSON.

  Generates a complete data export including user profile, follows, votes, and event history.
  Sensitive fields are anonymized by filtering to only essential attributes. Publishes a
  `PersonalDataRequested` event upon completion.
  """
  @spec download_associated_data(Scope.t()) :: {:ok, binary()} | {:error, term()}
  def download_associated_data(scope) do
    try do
      user = User.preload(scope.user)
      votes = Sessions.viewer_votes(user)
      events = Store.read("user-#{scope.user.id}", :raw)

      %{
        metadata: %{
          generated_at: DateTime.utc_now(),
          host: System.get_env("PHX_HOST", "localhost"),
          version: to_string(Application.spec(:premiere_ecoute)[:vsn])
        },
        data: %{profile: scope.user, activity: %{follows: user.channels, votes: votes}},
        events: events
      }
      |> Jason.encode!()
      |> Jason.decode!()
      |> anonym(["data", "activity", "follows"], ["id"])
      |> anonym(["data", "activity", "votes"], ["session_id", "track_id", "value", "inserted_at"])
      |> Jason.encode!()
      |> then(fn data -> {:ok, data} end)
    rescue
      error ->
        Logger.error("#{inspect(error)}")
        {:error, "Cannot generate associated data"}
    end
    |> Store.any("user", fn {result, _} -> %PersonalDataRequested{id: scope.user.id, result: result} end)
  end

  defp maybe_delete_votes(multi, %{twitch: %{user_id: twitch_user_id}}) do
    multi
    |> Ecto.Multi.delete_all(:votes, from(v in Vote, where: v.viewer_id == ^twitch_user_id))
    |> Ecto.Multi.delete_all(:wrapped_drafts, from(d in Draft, where: d.viewer_id == ^twitch_user_id))
  end

  defp maybe_delete_votes(multi, _user) do
    Ecto.Multi.put(multi, :votes, [])
  end

  defp anonym(data, path, keys) do
    update_in(data, path, fn channels -> channels |> Enum.map(&Map.take(&1, keys)) end)
  end

  @doc """
  Permanently deletes a user account and all associated data.

  Performs cascading deletion of tokens, follows (as viewer and streamer), votes, and listening
  sessions. The entire operation runs in a database transaction and publishes an `AccountDeleted`
  event. Rollback occurs if any step fails.
  """
  @spec delete_account(Scope.t()) :: {:ok, User.t()} | {:error, term()}
  def delete_account(scope) do
    user = scope.user
    # Collected before the transaction: the DB cascade removes podcast rows, so we capture the
    # storage keys first and purge the (external) objects after a successful deletion.
    podcast_keys = Podcasts.user_storage_keys(user)

    Ecto.Multi.new()
    |> Ecto.Multi.delete_all(:tokens, Token.by_user_and_contexts_query(user, :all))
    |> Ecto.Multi.delete_all(:follower_follows, from(f in Follow, where: f.follower_id == ^user.id))
    |> Ecto.Multi.delete_all(:followed_follows, from(f in Follow, where: f.followed_id == ^user.id))
    |> maybe_delete_votes(user)
    |> Ecto.Multi.delete_all(:sessions, from(s in ListeningSession, where: s.user_id == ^user.id))
    |> Ecto.Multi.delete(:user, user)
    |> Ecto.Multi.run(:event, fn _, _ ->
      :ok = Store.append(%AccountDeleted{id: user.id}, stream: "user")
      {:ok, nil}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{user: deleted_user}} ->
        Podcasts.purge_keys(podcast_keys)
        {:ok, deleted_user}

      {:error, _step, changeset, _changes} ->
        {:error, changeset}
    end
  end
end
