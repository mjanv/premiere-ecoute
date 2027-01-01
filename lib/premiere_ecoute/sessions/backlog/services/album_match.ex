defmodule PremiereEcoute.Sessions.Backlog.Services.AlbumMatch do
  @moduledoc """
  Finds on Spotify the album an entry of a backlog is waiting for.
  """

  alias PremiereEcoute.Apis
  alias PremiereEcoute.Sessions.Backlog.Entry

  # An advance single often has the title of its album
  @single_tracks 3

  @link ~r"^(?:spotify:album:|https?://open\.spotify\.com/(?:[\w-]+/)?album/)?([A-Za-z0-9]{22})(?:[?/#].*)?$"

  @typedoc "An album of Spotify, with what an entry keeps of it"
  @type album :: %{
          album_id: String.t(),
          name: String.t(),
          artist: String.t() | nil,
          cover_url: String.t() | nil,
          release_date: Date.t() | nil,
          total_tracks: integer() | nil
        }

  @doc """
  Albums of Spotify that may be the one of an entry.

  Without a title, those of its artist since the start of the expected period, or since the entry was added when nothing is known.
  """
  @spec candidates(Entry.t()) :: {:ok, [album()]} | {:error, term()}
  def candidates(%Entry{name: nil} = entry) do
    since = since(entry)

    with {:ok, albums} <- artist_albums(entry, since) do
      albums
      |> Enum.map(&to_entry/1)
      |> Enum.filter(&(&1.release_date && Date.compare(&1.release_date, since) != :lt))
      |> Enum.sort_by(& &1.release_date, {:desc, Date})
      |> then(&{:ok, &1})
    end
  end

  def candidates(%Entry{name: name, artist: artist}) do
    with {:ok, albums} <- Apis.spotify().search_albums("#{artist} #{name}"), do: {:ok, Enum.map(albums, &to_entry/1)}
  end

  defp artist_albums(%{artist_id: id}, _since) when is_binary(id), do: Apis.spotify().get_artist_albums(id)

  defp artist_albums(%{artist: artist}, since) do
    with {:ok, albums} <- Apis.spotify().search_albums(~s(artist:"#{artist}" year:#{since.year}-#{since.year + 1})) do
      {:ok, Enum.filter(albums, &same?(artist_name(&1), artist))}
    end
  end

  defp since(%{release_date: %Date{} = date}), do: date
  defp since(%{inserted_at: added}), do: DateTime.to_date(added)

  @doc """
  The album of an entry when there is no doubt: the only one with its title and artist, more than a few tracks, and not out before the
  expected period. There is always a doubt without a title.
  """
  @spec exact(Entry.t(), [album()]) :: {:ok, album()} | :none
  def exact(%Entry{name: nil}, _albums), do: :none

  def exact(%Entry{} = entry, albums) do
    case Enum.filter(albums, &exact?(&1, entry)) do
      [album] -> {:ok, album}
      _ -> :none
    end
  end

  defp exact?(album, entry) do
    same?(album.name, entry.name) and same?(album.artist, entry.artist) and (album.total_tracks || 0) > @single_tracks and
      not out_before?(album.release_date, entry.release_date)
  end

  defp out_before?(%Date{} = out, %Date{} = expected), do: Date.compare(out, expected) == :lt
  defp out_before?(_out, _expected), do: false

  defp same?(a, b), do: normalize(a) == normalize(b)

  defp normalize(text) do
    text
    |> to_string()
    |> String.normalize(:nfd)
    |> String.replace(~r/\p{Mn}/u, "")
    |> String.downcase()
    |> String.split()
    |> Enum.join(" ")
  end

  @doc "What an entry keeps of an album of Spotify."
  @spec to_entry(map()) :: album()
  def to_entry(%{provider_ids: %{spotify: id}} = album) do
    %{
      album_id: id,
      name: album.name,
      artist: artist_name(album),
      cover_url: album.cover_url,
      release_date: album.release_date,
      total_tracks: album.total_tracks
    }
  end

  defp artist_name(%{artists: [%{name: name} | _]}), do: name
  defp artist_name(%{artist: %{name: name}}), do: name
  defp artist_name(_album), do: nil

  @doc "Reads the Spotify identifier of an album from its link, its URI or itself."
  @spec album_id(term()) :: {:ok, String.t()} | :error
  def album_id(text) when is_binary(text) do
    case Regex.run(@link, String.trim(text)) do
      [_, id] -> {:ok, id}
      nil -> :error
    end
  end

  def album_id(_other), do: :error
end
