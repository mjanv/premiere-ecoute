defmodule PremiereEcoute.Sessions.Backlog.Services.BacklogItems do
  @moduledoc """
  The backlog of a streamer as the MCP server and the REST API show it: plain maps, dates as texts.

  It reads what they receive, refuses what it does not understand before changing anything, and leaves the rules to
  `PremiereEcoute.Sessions.Backlog`. A missing field is left alone; an empty or `nil` one clears the value.
  """

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Apis
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.Backlog.Entry
  alias PremiereEcoute.Sessions.Backlog.Release
  alias PremiereEcoute.Sessions.Backlog.Services.AlbumMatch

  @limit 50
  @states ~w(ready coming done)

  @typedoc "Fields by name, as in the schemas of the API"
  @type params :: %{String.t() => term()}
  @type error :: {:error, :not_found | String.t()}

  @doc "Whether a user can have a backlog, and has it."
  @spec access(User.t()) :: :ok | {:error, :not_streamer | :disabled}
  def access(%User{role: role} = user) when role in [:streamer, :admin],
    do: if(Backlog.enabled?(user), do: :ok, else: {:error, :disabled})

  def access(%User{}), do: {:error, :not_streamer}

  @doc """
  Lists the items, those planned first, by day. Without a `state`, what was not listened to yet. 50 items at most, out of `total`.
  """
  @spec list(User.t(), params()) :: {:ok, %{items: [map()], total: non_neg_integer()}} | error()
  def list(user, params) do
    with {:ok, state} <- read_state(params["state"]),
         {:ok, from} <- read_day(params["planned_from"], "planned_from"),
         {:ok, to} <- read_day(params["planned_to"], "planned_to") do
      entries =
        user.id
        |> Backlog.list_for_user()
        |> Enum.filter(&(in_state?(&1, state) and between?(&1.planned_on, from, to)))
        |> Enum.sort_by(&{&1.planned_on || ~D[9999-12-31], &1.position}, &before?/2)

      today = today(user)
      {:ok, %{items: entries |> Enum.take(@limit) |> Enum.map(&format(&1, today)), total: length(entries)}}
    end
  end

  defp before?({day, position}, {day, other}), do: position <= other
  defp before?({day, _}, {other, _}), do: Date.compare(day, other) != :gt

  @doc "Adds an album of Spotify, or one that is not out yet, planned on a day if one is given."
  @spec add(User.t(), params()) :: {:ok, map()} | error()
  def add(user, params) do
    with {:ok, changes} <- read(params),
         {:ok, attrs} <- added(changes),
         {:ok, entry} <- Backlog.add_entry(user.id, attrs),
         {:ok, entry} <- plan(user, entry, changes) do
      {:ok, format(entry, today(user))}
    else
      error -> error(error)
    end
  end

  defp added(%{album: album}), do: {:ok, Map.take(album, [:album_id, :name, :artist, :cover_url, :release_date])}
  defp added(%{attrs: %{artist: artist} = attrs}) when is_binary(artist), do: {:ok, attrs}
  defp added(_changes), do: {:error, "Give either spotify_album or artist."}

  @doc "Changes an item, plans it on a day, or takes it off the planning."
  @spec update(User.t(), integer(), params()) :: {:ok, map()} | error()
  def update(user, id, params) do
    with {:ok, entry} <- Backlog.get_entry(user.id, id),
         :ok <- open(entry),
         {:ok, changes} <- read(params),
         {:ok, entry} <- change(user, entry, changes.attrs),
         {:ok, entry} <- link(user, entry, changes),
         {:ok, entry} <- plan(user, entry, changes) do
      {:ok, format(entry, today(user))}
    else
      error -> error(error)
    end
  end

  defp open(entry) do
    if Backlog.state(entry) == :done,
      do: {:error, "This album was already listened to. Add it again to listen to it again."},
      else: :ok
  end

  defp change(_user, entry, attrs) when attrs == %{}, do: {:ok, entry}

  # The picture and the identifier are those of the artist it had
  defp change(user, %{artist: before} = entry, %{artist: artist} = attrs) when artist != before,
    do: Backlog.update_entry(user.id, entry.id, Map.merge(attrs, %{artist_id: nil, cover_url: nil}))

  defp change(user, entry, attrs), do: Backlog.update_entry(user.id, entry.id, attrs)

  defp link(user, entry, %{album: album}), do: Backlog.link_album(user.id, entry.id, album)
  defp link(_user, entry, _changes), do: {:ok, entry}

  defp plan(user, entry, %{planned_on: day}), do: Backlog.plan_entry(user.id, entry.id, day)
  defp plan(_user, entry, _changes), do: {:ok, entry}

  @doc "Removes an item."
  @spec remove(User.t(), integer()) :: :ok | error()
  def remove(user, id), do: with({:ok, _entry} <- Backlog.remove_entry(user.id, id), do: :ok)

  @doc "Sentence for an error, in English as the protocols are."
  @spec message(:not_found | String.t()) :: String.t()
  def message(:not_found), do: "Item not found in your backlog."
  def message(text) when is_binary(text), do: text

  # Everything is read before anything changes
  defp read(params) do
    with {:ok, attrs} <- read_attrs(params),
         {:ok, planned} <- read_planned(params),
         {:ok, album} <- read_album(params["spotify_album"]) do
      {:ok, %{attrs: attrs} |> Map.merge(planned) |> Map.merge(album)}
    end
  end

  defp read_attrs(params) do
    Enum.reduce_while(
      [artist: "artist", name: "title", release: "release", release_estimated: "release_estimated"],
      {:ok, %{}},
      fn
        {key, field}, {:ok, attrs} ->
          with {:ok, value} <- Map.fetch(params, field),
               {:ok, value} <- read_value(key, value) do
            {:cont, {:ok, Map.put(attrs, key, value)}}
          else
            :error -> {:cont, {:ok, attrs}}
            {:error, reason} -> {:halt, {:error, "#{field} #{reason}"}}
          end
      end
    )
  end

  defp read_value(:release, text) do
    case Release.parse(text) do
      {:ok, _release} -> {:ok, text}
      {:error, _reason} -> {:error, "must be like 2027-05-14, 2027-05, 2027-Q2 or 2027, or empty when it is unknown."}
    end
  end

  defp read_value(:release_estimated, nil), do: {:ok, false}
  defp read_value(:release_estimated, value) when is_boolean(value), do: {:ok, value}
  defp read_value(:release_estimated, _value), do: {:error, "must be true or false."}
  defp read_value(_key, nil), do: {:ok, nil}
  defp read_value(_key, text) when is_binary(text), do: {:ok, if(String.trim(text) == "", do: nil, else: String.trim(text))}
  defp read_value(_key, _value), do: {:error, "must be a text."}

  defp read_planned(%{"planned_on" => text}) do
    with {:ok, day} <- read_day(text, "planned_on"), do: {:ok, %{planned_on: day}}
  end

  defp read_planned(_params), do: {:ok, %{}}

  defp read_day(text, _field) when text in [nil, ""], do: {:ok, nil}

  defp read_day(text, field) do
    case is_binary(text) && Date.from_iso8601(text) do
      {:ok, day} -> {:ok, day}
      _ -> {:error, "#{field} must be a day like 2027-05-14."}
    end
  end

  defp read_album(link) when link in [nil, ""], do: {:ok, %{}}

  defp read_album(link) do
    with {:link, {:ok, id}} <- {:link, if(is_binary(link), do: AlbumMatch.album_id(link), else: :error)},
         {:ok, album} <- Apis.spotify().get_album(id) do
      {:ok, %{album: AlbumMatch.to_entry(album)}}
    else
      {:link, :error} ->
        {:error, "spotify_album must be the ID or the link of an album on Spotify, not an ID of Premiere Ecoute."}

      _failure ->
        {:error, "This album was not found on Spotify."}
    end
  end

  defp read_state(state) when state in [nil, ""], do: {:ok, nil}
  defp read_state(state) when state in @states, do: {:ok, state}
  defp read_state(_state), do: {:error, "state must be one of: #{Enum.join(@states, ", ")}."}

  defp in_state?(entry, nil), do: state(entry) != "done"
  defp in_state?(entry, state), do: state(entry) == state

  # Without an idea of its release, it is still to come
  defp state(entry) do
    case Backlog.state(entry) do
      :no_date -> "coming"
      state -> to_string(state)
    end
  end

  defp between?(_day, nil, nil), do: true
  defp between?(nil, _from, _to), do: false

  defp between?(day, from, to),
    do: (is_nil(from) or Date.compare(day, from) != :lt) and (is_nil(to) or Date.compare(day, to) != :gt)

  defp today(user) do
    case DateTime.now(Accounts.profile(user, [:timezone], "UTC"), Tzdata.TimeZoneDatabase) do
      {:ok, now} -> DateTime.to_date(now)
      {:error, _reason} -> Date.utc_today()
    end
  end

  defp error({:error, %Ecto.Changeset{} = changeset}) do
    {field, [message | _]} = changeset |> Repo.traverse_errors() |> Enum.at(0)
    {:error, "#{if field == :name, do: "title", else: field} #{message}"}
  end

  defp error({:error, :already_exists}), do: {:error, "This album is already in your backlog."}
  defp error(error), do: error

  defp format(%Entry{} = entry, today) do
    state = state(entry)
    release = entry |> Entry.release() |> Release.format()
    missed = if Backlog.missed?(entry, today), do: [:not_streamed], else: []
    no_release = if state == "coming" and is_nil(release), do: [:no_release], else: []

    %{
      id: entry.id,
      title: entry.name,
      artist: entry.artist,
      spotify_album_id: entry.album_id,
      cover_url: entry.cover_url,
      state: state,
      release: release,
      release_estimated: entry.release_estimated,
      planned_on: entry.planned_on && Date.to_iso8601(entry.planned_on),
      suggested_by: if(entry.source == :viewer, do: entry.submitter),
      session_id: if(state == "done", do: entry.session_id),
      warnings: if(state == "done", do: [], else: missed ++ no_release ++ Backlog.warnings(entry))
    }
  end
end
