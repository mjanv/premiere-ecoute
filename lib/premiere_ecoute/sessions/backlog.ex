defmodule PremiereEcoute.Sessions.Backlog do
  @moduledoc """
  Context for managing a streamer's backlog of albums.

  Streamers list the albums they want to listen to, released or not. They start a session from one of them, or draw one at random. Viewers can
  also submit albums to the list via a public page.
  """

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.PubSub
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Queries
  alias PremiereEcoute.Sessions.Backlog.Release
  alias PremiereEcoute.Sessions.Backlog.Services.PlanningCalendar
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcouteCore.FeatureFlag

  @type warning :: :before_release | :unconfirmed_release | :to_find
  @type state :: :done | :ready | :coming | :no_date
  @type error :: {:error, :not_found | Ecto.Changeset.t()}

  @doc "Whether a user has the backlog and its planning, which are behind the feature flag `backlog`."
  @spec enabled?(User.t()) :: boolean()
  def enabled?(%User{} = user), do: FeatureFlag.enabled?(:backlog, for: user)

  @doc "Subscribes to `:backlog_changed`, sent after any change of the list of a user."
  @spec subscribe(integer()) :: :ok | {:error, term()}
  def subscribe(user_id), do: PubSub.subscribe(topic(user_id))

  defp topic(user_id), do: "backlog:#{user_id}"

  defp changed({:ok, _entry} = result, user_id) do
    PubSub.broadcast(topic(user_id), :backlog_changed)
    result
  end

  defp changed(error, _user_id), do: error

  @doc """
  Returns the entries of a user, ordered by most recently added.
  """
  @spec list_for_user(integer()) :: [Entry.t()]
  def list_for_user(user_id), do: user_id |> Queries.newest_first() |> Repo.all()

  @doc "Returns an entry of the user."
  @spec get_entry(integer(), integer()) :: {:ok, Entry.t()} | {:error, :not_found}
  def get_entry(user_id, entry_id) do
    case Entry |> Repo.get_by(id: entry_id, user_id: user_id) |> Repo.preload(:session) do
      nil -> {:error, :not_found}
      entry -> {:ok, entry}
    end
  end

  @doc "Returns the entries of an artist the user still waits for, whatever the case of the name."
  @spec waiting_for_artist(integer(), String.t()) :: [Entry.t()]
  def waiting_for_artist(user_id, artist), do: user_id |> Queries.to_come(String.trim(artist)) |> Repo.all()

  @doc """
  Where an entry is at: listened to, on Spotify, or not yet, with or without an idea of its release.
  """
  @spec state(Entry.t()) :: state()
  def state(%Entry{session: %ListeningSession{status: :stopped}}), do: :done
  def state(%Entry{album_id: id}) when is_binary(id), do: :ready
  def state(%Entry{release_precision: :unknown}), do: :no_date
  def state(%Entry{}), do: :coming

  @doc """
  The day of an entry in the planning: the one it is planned on, or the one it was listened to, in the given timezone, once it is done.
  """
  @spec day(Entry.t(), String.t()) :: Date.t() | nil
  def day(%Entry{session: %ListeningSession{status: :stopped, started_at: %DateTime{} = at}}, timezone) do
    at |> DateTime.shift_zone!(timezone, Tzdata.TimeZoneDatabase) |> DateTime.to_date()
  end

  def day(%Entry{planned_on: date}, _timezone), do: date

  @doc "The entries on each day, in the given timezone. Those that are done come first, as they were listened to."
  @spec by_day([Entry.t()], String.t()) :: %{Date.t() => [Entry.t()]}
  def by_day(entries, timezone) do
    entries
    |> Enum.sort_by(&{state(&1) != :done, &1.position, &1.id})
    |> Enum.group_by(&day(&1, timezone))
    |> Map.delete(nil)
  end

  @doc "Whether the day of an entry is over without a session."
  @spec missed?(Entry.t(), Date.t()) :: boolean()
  def missed?(%Entry{planned_on: nil}, _today), do: false
  def missed?(%Entry{session: %ListeningSession{status: status}}, _today) when status in [:active, :stopped], do: false
  def missed?(%Entry{planned_on: date}, today), do: Date.compare(date, today) == :lt

  @doc "What may go wrong on the day an entry is planned. It never prevents planning it."
  @spec warnings(Entry.t()) :: [warning()]
  def warnings(%Entry{planned_on: nil}), do: []
  def warnings(%Entry{album_id: id}) when is_binary(id), do: []
  def warnings(%Entry{searched_at: %DateTime{}}), do: [:to_find]
  def warnings(%Entry{release_date: nil}), do: [:unconfirmed_release]

  def warnings(%Entry{planned_on: day, release_date: date} = entry) do
    cond do
      Date.compare(day, date) == :lt ->
        [:before_release]

      entry.release_estimated ->
        [:unconfirmed_release]

      entry.release_precision != :day and Date.compare(day, Release.last_day(Entry.release(entry))) != :gt ->
        [:unconfirmed_release]

      true ->
        []
    end
  end

  @doc "Whether anyone can see the planning of a streamer. It is private until they publish it."
  @spec planning_public?(User.t()) :: boolean()
  def planning_public?(%User{} = user), do: Accounts.profile(user, [:backlog_settings, :public_planning], false)

  @doc "Makes the planning of a streamer public, or private again."
  @spec publish_planning(User.t(), boolean()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def publish_planning(%User{} = user, public?) do
    user |> Accounts.edit_user_profile(%{backlog_settings: %{public_planning: public?}}) |> changed(user.id)
  end

  @doc "Returns a streamer who has a planning and made it public, `nil` otherwise."
  @spec get_public_planner(String.t()) :: User.t() | nil
  def get_public_planner(username) do
    with %User{role: role} = user when role in [:streamer, :admin] <- Accounts.get_user_by_username(username),
         true <- enabled?(user) and planning_public?(user) do
      user
    else
      _ -> nil
    end
  end

  @doc """
  Returns what anyone can see of the planning of a streamer, from the first day to the last: the albums to come and those listened to, without
  those that were missed nor the private sessions.
  """
  @spec public_planning(User.t()) :: [Entry.t()]
  def public_planning(%User{} = user), do: user |> public_days() |> Enum.map(&elem(&1, 1))

  @doc "Renders the public planning of a streamer for the calendar apps. `url` is its page."
  @spec render_calendar(User.t(), String.t()) :: String.t()
  def render_calendar(%User{} = user, url), do: PlanningCalendar.render(user.username, public_days(user), url)

  defp public_days(user) do
    timezone = Accounts.profile(user, [:timezone], "UTC")
    today = timezone |> DateTime.now!(Tzdata.TimeZoneDatabase) |> DateTime.to_date()

    for {day, entries} <- user.id |> Queries.shareable() |> Repo.all() |> by_day(timezone) |> Enum.sort_by(&elem(&1, 0), Date),
        entry <- entries,
        not missed?(entry, today),
        do: {day, entry}
  end

  @doc "Returns the entries planned on a day, in their order, with those that are done."
  @spec planned_on(integer(), Date.t()) :: [Entry.t()]
  def planned_on(user_id, date), do: user_id |> Queries.planned_on(date) |> Repo.all()

  @doc """
  Plans an entry on a day, or takes it out of the planning without a date.

  It goes last of the day, or before the entry given in `:before`.
  """
  @spec plan_entry(integer(), integer(), Date.t() | nil, before: integer() | nil) :: {:ok, Entry.t()} | error()
  def plan_entry(user_id, entry_id, date, opts \\ [])

  def plan_entry(user_id, entry_id, nil, _opts) do
    with {:ok, entry} <- get_entry(user_id, entry_id) do
      entry |> Ecto.Changeset.change(planned_on: nil, position: 0, searched_at: nil) |> save()
    end
    |> changed(user_id)
  end

  def plan_entry(user_id, entry_id, %Date{} = date, opts) do
    Repo.transact(fn ->
      with {:ok, entry} <- get_entry(user_id, entry_id) do
        others = user_id |> planned_on(date) |> Enum.reject(&(&1.id == entry.id))
        place = Enum.find_index(others, &(&1.id == opts[:before])) || length(others)

        others
        |> List.insert_at(place, entry)
        |> Enum.with_index()
        |> Enum.each(fn {planned, position} ->
          # What was not found on another day may be on this one
          searched_at = if planned.planned_on == date, do: planned.searched_at
          Repo.update!(Ecto.Changeset.change(planned, planned_on: date, position: position, searched_at: searched_at))
        end)

        get_entry(user_id, entry_id)
      end
    end)
    |> changed(user_id)
  end

  # In the morning of the streamer, when the releases of the day are on Spotify
  @search_hour 6

  @doc "Returns the entries without an album planned today for the users for whom it is 6 AM: those to look for on Spotify."
  @spec due_for_search(DateTime.t()) :: [Entry.t()]
  def due_for_search(%DateTime{} = now) do
    today = DateTime.to_date(now)

    Date.add(today, -1)
    |> Queries.to_search(Date.add(today, 1))
    |> Repo.all()
    |> Enum.filter(&(search_time?(&1, now) and enabled?(&1.user)))
  end

  defp search_time?(%Entry{user: user, planned_on: day}, now) do
    case DateTime.shift_zone(now, Accounts.profile(user, [:timezone], "UTC"), Tzdata.TimeZoneDatabase) do
      {:ok, local} -> local.hour == @search_hour and DateTime.to_date(local) == day
      {:error, _reason} -> false
    end
  end

  @doc "Marks an entry whose album was looked for on its day and not found for sure: its user chooses it."
  @spec mark_to_find(Entry.t()) :: {:ok, Entry.t()} | error()
  def mark_to_find(%Entry{user_id: user_id} = entry) do
    entry |> Ecto.Changeset.change(searched_at: DateTime.utc_now(:second)) |> save() |> changed(user_id)
  end

  @doc """
  Adds an album to the streamer's list.

  Without an `album_id`, it is an album that is not on Spotify yet, or only an artist without a `name`. An album already in the list is
  returned as it is, and opened again when it was done. Returns `{:error, changeset}` on failure.
  """
  @spec add_entry(integer(), map()) :: {:ok, Entry.t()} | {:error, Ecto.Changeset.t()} | {:error, :already_exists}
  def add_entry(user_id, attrs) do
    attrs = Map.merge(attrs, %{user_id: user_id, source: :streamer})

    with {:error, changeset} <- insert(attrs) do
      if duplicate?(changeset), do: reopen(user_id, attrs), else: {:error, changeset}
    end
    |> changed(user_id)
  end

  @doc "Whether viewers can add albums to the list of a streamer. They can until the streamer closes the submissions."
  @spec submissions_open?(User.t()) :: boolean()
  def submissions_open?(%User{} = user), do: Accounts.profile(user, [:backlog_settings, :viewer_submissions], true)

  @doc "Opens the list of a streamer to the albums of viewers, or closes it."
  @spec open_submissions(User.t(), boolean()) :: {:ok, User.t()} | {:error, Ecto.Changeset.t()}
  def open_submissions(%User{} = user, open?),
    do: Accounts.edit_user_profile(user, %{backlog_settings: %{viewer_submissions: open?}})

  @doc """
  Adds a viewer-submitted album to the streamer's backlog.

  Returns `{:ok, entry}` on success, `{:error, :closed}` if the streamer closed the submissions, `{:error, :already_exists}` if the album
  is already in the list, or `{:error, changeset}` on validation failure.
  """
  @spec add_viewer_entry(integer(), map(), String.t()) ::
          {:ok, Entry.t()} | {:error, Ecto.Changeset.t()} | {:error, :already_exists | :closed}
  def add_viewer_entry(user_id, %{album_id: _album_id} = attrs, submitter) do
    attrs = Map.merge(attrs, %{user_id: user_id, source: :viewer, submitter: submitter})

    if user_id |> Accounts.get_user!() |> submissions_open?() do
      with {:error, changeset} <- insert(attrs) do
        if duplicate?(changeset), do: {:error, :already_exists}, else: {:error, changeset}
      end
      |> changed(user_id)
    else
      {:error, :closed}
    end
  end

  defp insert(attrs) do
    with {:ok, entry} <- %Entry{} |> Entry.changeset(attrs) |> Repo.insert() do
      {:ok, %{entry | session: nil}}
    end
  end

  defp duplicate?(%Ecto.Changeset{errors: errors}) do
    Enum.any?(errors, fn {_field, {_message, meta}} -> Keyword.get(meta, :constraint) == :unique end)
  end

  defp reopen(user_id, attrs) do
    case user_id |> same_album(attrs) |> Repo.one() |> Repo.preload(:session) do
      nil -> {:error, :already_exists}
      entry -> if state(entry) == :done, do: entry |> Ecto.Changeset.change(reopened()) |> save(), else: {:ok, entry}
    end
  end

  defp reopened, do: %{session_id: nil, planned_on: nil}

  defp same_album(user_id, %{album_id: album_id}) when is_binary(album_id), do: Queries.of_album(user_id, album_id)
  defp same_album(user_id, %{artist: artist, name: name}), do: Queries.to_come(user_id, artist, name)

  defp save(changeset) do
    with {:ok, entry} <- Repo.update(changeset), do: {:ok, Repo.preload(entry, :session, force: true)}
  end

  @doc "Changes the title, the artist or the release of an entry. What is not in `attrs` stays as it is."
  @spec update_entry(integer(), integer(), map()) :: {:ok, Entry.t()} | error()
  def update_entry(user_id, entry_id, attrs) do
    attrs = Map.take(attrs, [:name, :artist, :artist_id, :cover_url, :release, :release_date, :release_estimated])

    with {:ok, entry} <- get_entry(user_id, entry_id) do
      entry |> Entry.changeset(attrs) |> save()
    end
    |> changed(user_id)
  end

  @doc """
  Gives its Spotify album to an entry, with its title, artist, cover and release date.

  When another entry already has this album, both become that one.
  """
  @spec link_album(integer(), integer(), map()) :: {:ok, Entry.t()} | error()
  def link_album(user_id, entry_id, %{album_id: album_id} = attrs) when is_binary(album_id) do
    attrs = Map.take(attrs, [:album_id, :name, :artist, :cover_url, :release_date])

    Repo.transact(fn ->
      with {:ok, entry} <- get_entry(user_id, entry_id) do
        case user_id |> same_album(attrs) |> Repo.one() |> Repo.preload(:session) do
          %Entry{id: id} = other when id != entry.id -> merge(entry, other)
          _ -> entry |> Entry.changeset(attrs) |> save()
        end
      end
    end)
    |> changed(user_id)
  end

  defp merge(entry, other) do
    with {:ok, _entry} <- Repo.delete(entry) do
      changes = if state(other) == :done, do: reopened(), else: %{planned_on: other.planned_on, position: other.position}

      changes =
        if changes.planned_on, do: changes, else: Map.merge(changes, %{planned_on: entry.planned_on, position: entry.position})

      other |> Ecto.Changeset.change(changes) |> save()
    end
  end

  @doc "Links a session to the entry of its album in the list of its streamer, if there is one that is not done."
  @spec link_session(ListeningSession.t()) :: :ok
  def link_session(%ListeningSession{user_id: user_id, album: %{provider_ids: %{spotify: album_id}}} = session) do
    with %Entry{} = entry <- user_id |> same_album(%{album_id: album_id}) |> Repo.one() |> Repo.preload(:session),
         true <- state(entry) != :done do
      entry |> Ecto.Changeset.change(session_id: session.id) |> save() |> changed(user_id)
    end

    :ok
  end

  def link_session(%ListeningSession{}), do: :ok

  @doc """
  Removes an entry from the backlog.

  Returns `{:ok, entry}` on success or `{:error, :not_found}` if the entry
  does not exist or does not belong to the user.
  """
  @spec remove_entry(integer(), integer()) :: {:ok, Entry.t()} | {:error, :not_found}
  def remove_entry(user_id, entry_id) do
    with {:ok, entry} <- get_entry(user_id, entry_id) do
      Repo.delete(entry, stale_error_field: :id)
    end
    |> changed(user_id)
  end

  @doc "Removes several entries of a user at once. Returns the count of deleted entries, without those of someone else."
  @spec remove_entries(integer(), [integer()]) :: non_neg_integer()
  def remove_entries(user_id, ids) do
    {count, _} = user_id |> Queries.among(ids) |> Repo.delete_all()
    changed({:ok, count}, user_id)
    count
  end

  @doc """
  Returns the total number of entries in the user's backlog.
  """
  @spec count_for_user(integer()) :: non_neg_integer()
  def count_for_user(user_id), do: user_id |> Queries.of_user() |> Repo.aggregate(:count)

  @doc """
  Returns a random album for the given user, among those on Spotify that are neither planned nor listened to.

  Returns `nil` if there is none.
  """
  @spec random_entry(integer()) :: Entry.t() | nil
  def random_entry(user_id), do: user_id |> Queries.random() |> Repo.one()
end
