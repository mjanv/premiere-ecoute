defmodule PremiereEcoute.Awards.Nominee do
  @moduledoc """
  Album competing in an award.

  Either an album the streamer listened to in a session of the year (`:session`, with the best viewer score of its sessions as a hint) or an album picked outside of the sessions (`:outside`). Name, artist and cover are a snapshot so that outside albums need no discography record.
  """

  use PremiereEcouteCore.Aggregate,
    json: [:id, :source, :spotify_id, :name, :artist, :cover_url, :viewer_score]

  alias PremiereEcoute.Awards.Award
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession

  @type t :: %__MODULE__{
          id: integer() | nil,
          source: :session | :outside,
          spotify_id: String.t() | nil,
          name: String.t() | nil,
          artist: String.t() | nil,
          cover_url: String.t() | nil,
          viewer_score: float() | nil,
          award_id: integer() | nil,
          album_id: integer() | nil,
          session_id: integer() | nil,
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }

  schema "award_nominees" do
    field :source, Ecto.Enum, values: [:session, :outside]
    field :spotify_id, :string
    field :name, :string
    field :artist, :string
    field :cover_url, :string
    field :viewer_score, :float

    belongs_to :award, Award
    belongs_to :album, Album
    belongs_to :session, ListeningSession

    timestamps(type: :utc_datetime)
  end

  @doc "Nominee changeset."
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(nominee, attrs) do
    nominee
    |> cast(attrs, [:source, :spotify_id, :name, :artist, :cover_url, :viewer_score, :award_id, :album_id, :session_id])
    |> validate_required([:source, :name, :artist, :award_id])
    |> validate_length(:name, min: 1, max: 255)
    |> validate_length(:artist, min: 1, max: 255)
    |> unique_constraint([:award_id, :album_id])
    |> unique_constraint([:award_id, :spotify_id])
    |> foreign_key_constraint(:award_id)
  end
end
