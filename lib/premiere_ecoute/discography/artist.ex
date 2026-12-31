defmodule PremiereEcoute.Discography.Artist do
  @moduledoc """
  Music artist in the discography system.

  An artist is a musician or band associated with albums. Artists are identified
  by their name and have a slug for URL-friendly references.
  """

  use PremiereEcouteCore.Aggregate,
    identity: [:name],
    json: [:id, :provider_ids, :name, :slug]

  defmodule Slug do
    @moduledoc false

    # Set once: `UniqueSlug` may change it at creation, and links must keep working
    use EctoAutoslugField.Slug, from: :name, to: :slug
  end

  alias PremiereEcoute.Discography.Artist.Slug
  alias PremiereEcoute.Discography.UniqueSlug
  alias PremiereEcoute.Events.ArtistAdded
  alias PremiereEcoute.Events.Store

  defmodule Image do
    @moduledoc false

    use Ecto.Schema
    import Ecto.Changeset

    @type t :: %__MODULE__{
            url: String.t() | nil,
            height: integer() | nil,
            width: integer() | nil
          }

    @primary_key false
    embedded_schema do
      field :url, :string
      field :height, :integer
      field :width, :integer
    end

    @doc "Builds an image changeset."
    @spec changeset(t(), map()) :: Ecto.Changeset.t()
    def changeset(image, attrs) do
      cast(image, attrs, [:url, :height, :width])
    end
  end

  @type t :: %__MODULE__{
          id: integer() | nil,
          provider_ids: %{optional(atom()) => String.t()},
          external_links: %{optional(String.t()) => String.t()},
          name: String.t() | nil,
          slug: String.t() | nil,
          images: [Image.t()],
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "artists" do
    field :provider_ids, PremiereEcouteCore.Ecto.Map, default: %{}
    field :external_links, :map, default: %{}
    field :name, :string
    field :slug, Slug.Type

    embeds_many :images, Image, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  defimpl String.Chars do
    def to_string(%{name: name}), do: name || ""
  end

  defimpl Phoenix.HTML.Safe do
    def to_iodata(%{name: name}), do: name || ""
  end

  @spec create(t() | map()) :: {:ok, t()} | {:error, Ecto.Changeset.t()}
  def create(%__MODULE__{} = artist) do
    artist
    |> Map.from_struct()
    |> Map.update(:images, [], fn images -> Enum.map(images, &Map.from_struct/1) end)
    |> then(fn attrs -> %__MODULE__{} |> changeset(attrs) |> UniqueSlug.put() |> Repo.insert() end)
    |> Store.ok("artist", fn artist -> %ArtistAdded{id: artist.id, name: artist.name} end)
  end

  def create(attrs) when is_map(attrs) do
    %__MODULE__{}
    |> changeset(attrs)
    |> UniqueSlug.put()
    |> Repo.insert()
    |> Store.ok("artist", fn artist -> %ArtistAdded{id: artist.id, name: artist.name} end)
  end

  @doc "Returns the image URL closest to the given size, or nil if no images."
  @spec image_url(t(), non_neg_integer()) :: String.t() | nil
  def image_url(%__MODULE__{images: []}, _size), do: nil

  def image_url(%__MODULE__{images: images}, size) do
    %Image{url: url} = Enum.min_by(images, fn img -> abs((img.height || 0) - size) end)
    url
  end

  @doc """
  Returns the cover of the latest record of each artist, to stand for the artists without an image.
  """
  @spec covers([integer()]) :: %{integer() => String.t()}
  def covers(ids) do
    albums =
      from(a in "albums",
        join: aa in "album_artists",
        on: aa.album_id == a.id,
        where: aa.artist_id in ^ids and not is_nil(a.cover_url),
        distinct: aa.artist_id,
        order_by: [aa.artist_id, desc_nulls_last: a.release_date],
        select: {aa.artist_id, a.cover_url}
      )

    singles =
      from(s in "singles",
        join: sa in "single_artists",
        on: sa.single_id == s.id,
        where: sa.artist_id in ^ids and not is_nil(s.cover_url),
        distinct: sa.artist_id,
        order_by: [sa.artist_id, desc: s.inserted_at],
        select: {sa.artist_id, s.cover_url}
      )

    Map.merge(Map.new(Repo.all(singles)), Map.new(Repo.all(albums)))
  end

  @doc "Returns the last N artists ordered by insertion date."
  @spec last(non_neg_integer()) :: [t()]
  def last(n \\ 5), do: all(order_by: [desc: :inserted_at], limit: n)

  @doc """
  Fetches an artist by slug, or `nil` when none matches.
  """
  @spec get_by_slug(String.t()) :: t() | nil
  def get_by_slug(slug), do: get_by(slug: slug)

  @doc """
  Finds an artist by its identifier on a music provider.
  """
  @spec find_by_provider(String.t(), atom()) :: t() | nil
  def find_by_provider(id, provider) do
    from(a in __MODULE__,
      where: fragment("?->>? = ?", a.provider_ids, ^to_string(provider), ^id)
    )
    |> Repo.one()
  end

  defp validate_external_links(%Ecto.Changeset{} = changeset) do
    case get_change(changeset, :external_links) do
      nil -> changeset
      links -> Enum.reduce(links, changeset, &validate_link/2)
    end
  end

  defp validate_link({_key, nil}, changeset), do: changeset

  defp validate_link({_key, url}, changeset) do
    if url =~ ~r/\Ahttps?:\/\/.+/i do
      changeset
    else
      add_error(changeset, :external_links, "contains invalid URL: #{url}")
    end
  end

  @doc """
  Builds an artist changeset, generating the slug from the name.
  """
  @spec changeset(Ecto.Schema.t(), map()) :: Ecto.Changeset.t()
  def changeset(artist, attrs) do
    artist
    |> cast(attrs, [:provider_ids, :external_links, :name])
    |> validate_required([:name])
    |> validate_external_links()
    |> unique_constraint(:name)
    |> cast_embed(:images)
    |> Slug.maybe_generate_slug()
    |> unique_constraint(:slug)
  end

  @doc "Returns the count of artists that have a Wikipedia external link."
  @spec count_enriched() :: non_neg_integer()
  def count_enriched do
    __MODULE__
    |> where([a], fragment("? \\? 'wikipedia'", a.external_links))
    |> count(:id)
  end

  @doc "Returns a random artist with missing informations"
  @spec random :: nil | t()
  def random do
    from(a in __MODULE__,
      where:
        fragment("? \\? 'wikipedia' = false", a.external_links) or
          fragment("? \\? 'genius' = false", a.external_links) or
          fragment("NOT (? \\? 'deezer')", a.provider_ids) or
          fragment("NOT (? \\? 'spotify')", a.provider_ids)
    )
    |> order_by(fragment("RANDOM()"))
    |> limit(1)
    |> Repo.one()
  end

  @doc "Counts the artists added during a year."
  @spec count_added(integer()) :: integer()
  def count_added(year) do
    Repo.aggregate(from(a in __MODULE__, where: fragment("extract(year from ?)", a.inserted_at) == ^year), :count)
  end

  @doc "Searches artists by name using case-insensitive fuzzy matching."
  @spec search(String.t()) :: [t()]
  def search(term) do
    pattern = "%#{term}%"

    __MODULE__
    |> where([a], ilike(a.name, ^pattern))
    |> order_by([a], asc: a.name)
    |> Repo.all()
  end
end

defimpl JSON.Encoder, for: PremiereEcoute.Discography.Artist do
  def encode(artist, encoder) do
    JSON.Encoder.Map.encode(Map.take(artist, [:id, :name, :slug]), encoder)
  end
end
