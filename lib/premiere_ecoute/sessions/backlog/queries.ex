defmodule PremiereEcoute.Sessions.Backlog.Queries do
  @moduledoc """
  Queries on the entries of a backlog. `PremiereEcoute.Sessions.Backlog` runs them.
  """

  import Ecto.Query

  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.ListeningSession

  @doc "The entries of a user."
  @spec of_user(integer()) :: Ecto.Query.t()
  def of_user(user_id), do: where(Entry, [p], p.user_id == ^user_id)

  @doc "The entries of a user among some identifiers."
  @spec among(integer(), [integer()]) :: Ecto.Query.t()
  def among(user_id, ids), do: user_id |> of_user() |> where([p], p.id in ^ids)

  @doc "The entries of a user, the last added first, with their session."
  @spec newest_first(integer()) :: Ecto.Query.t()
  def newest_first(user_id), do: user_id |> of_user() |> order_by([p], desc: p.inserted_at, desc: p.id) |> preload(:session)

  @doc "The entry of a user that has an album of Spotify."
  @spec of_album(integer(), String.t()) :: Ecto.Query.t()
  def of_album(user_id, album_id), do: user_id |> of_user() |> where([p], p.album_id == ^album_id)

  @doc "The entries of a user without an album yet, by an artist, whatever the case of the name."
  @spec to_come(integer(), String.t()) :: Ecto.Query.t()
  def to_come(user_id, artist) do
    user_id
    |> of_user()
    |> where([p], is_nil(p.album_id) and fragment("lower(?)", p.artist) == fragment("lower(?)", ^artist))
    |> order_by([p], p.id)
  end

  @doc "The same, with a title."
  @spec to_come(integer(), String.t(), String.t()) :: Ecto.Query.t()
  def to_come(user_id, artist, name),
    do: user_id |> to_come(artist) |> where([p], fragment("lower(?)", p.name) == fragment("lower(?)", ^name))

  @doc "The entries of a user planned on a day, in their order, with their session."
  @spec planned_on(integer(), Date.t()) :: Ecto.Query.t()
  def planned_on(user_id, date) do
    user_id |> of_user() |> where([p], p.planned_on == ^date) |> order_by([p], [p.position, p.id]) |> preload(:session)
  end

  @doc "The entries of a user with a day or a session, without those of a private session, with their session."
  @spec shareable(integer()) :: Ecto.Query.t()
  def shareable(user_id) do
    user_id
    |> of_user()
    |> join(:left, [p], s in assoc(p, :session))
    |> where([p, s], not is_nil(p.planned_on) or not is_nil(s.id))
    |> where([p, s], is_nil(s.id) or s.visibility != :private)
    |> preload([p, s], session: s)
  end

  @doc "The entries of everyone planned between two days that were not looked for on Spotify yet, with their user."
  @spec to_search(Date.t(), Date.t()) :: Ecto.Query.t()
  def to_search(from, to) do
    Entry
    |> where([p], is_nil(p.album_id) and is_nil(p.searched_at))
    |> where([p], p.planned_on >= ^from and p.planned_on <= ^to)
    |> order_by([p], p.id)
    |> preload(:user)
  end

  @doc "The entries of a user that are neither planned nor listened to."
  @spec waiting(integer()) :: Ecto.Query.t()
  def waiting(user_id) do
    stopped = from(s in ListeningSession, where: s.status == :stopped, select: s.id)

    user_id
    |> of_user()
    |> where([p], is_nil(p.planned_on))
    |> where([p], is_nil(p.session_id) or p.session_id not in subquery(stopped))
  end

  @doc "One entry at random among those of a user that are on Spotify, neither planned nor listened to."
  @spec random(integer()) :: Ecto.Query.t()
  def random(user_id) do
    user_id |> waiting() |> where([p], not is_nil(p.album_id)) |> order_by(fragment("RANDOM()")) |> limit(1)
  end
end
