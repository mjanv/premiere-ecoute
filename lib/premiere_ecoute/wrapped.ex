defmodule PremiereEcoute.Wrapped do
  @moduledoc """
  Viewer Wrapped: a yearly recap of the albums and singles a viewer voted on. Streamers get the year of their sessions (`streamer_year/2`).

  Read-only over Sessions and Discography. A recap is computed once in the background, stored as a frozen JSON snapshot (`PremiereEcoute.Wrapped.Recap`) and only rendered by the page.
  """

  use PremiereEcouteCore.Context

  alias PremiereEcoute.Collections
  alias PremiereEcoute.Discography
  alias PremiereEcoute.Sessions
  alias PremiereEcoute.Wrapped.Draft
  alias PremiereEcoute.Wrapped.MusicFriday
  alias PremiereEcoute.Wrapped.Recap
  alias PremiereEcoute.Wrapped.Services.BuildCards
  alias PremiereEcoute.Wrapped.Services.ComputeRecap
  alias PremiereEcoute.Wrapped.Services.PrepareDrafts
  alias PremiereEcoute.Wrapped.Services.ResolvePreviews
  alias PremiereEcoute.Wrapped.Services.ResolveRooms
  alias PremiereEcoute.Wrapped.Services.TrackUsage
  alias PremiereEcoute.Wrapped.StreamerYear
  alias PremiereEcoute.Wrapped.Usage

  defdelegate year?(year), to: Recap
  defdelegate version(), to: Recap
  defdelegate get_recap(user, year), to: Recap, as: :current
  defdelegate promoted?(recap), to: Recap
  defdelegate available_recap(user), to: Recap, as: :available
  defdelegate get_shared_recap(year, token), to: Recap, as: :shared
  defdelegate fetch_recap(id), to: Recap, as: :get
  defdelegate delete_recap(recap), to: Recap, as: :delete

  defdelegate topic(user), to: ComputeRecap
  defdelegate compute(user, year), to: ComputeRecap
  defdelegate request_recap(user, year), to: ComputeRecap, as: :request
  defdelegate schedule(year), to: ComputeRecap
  defdelegate schedule_missing(year), to: ComputeRecap
  defdelegate ensure_recap(user), to: ComputeRecap, as: :ensure
  defdelegate claim_recap(user, year), to: PrepareDrafts, as: :claim
  defdelegate prepare_guests(year), to: PrepareDrafts, as: :schedule
  defdelegate count_drafts(year), to: Draft, as: :ready
  defdelegate pending(), to: ComputeRecap

  defdelegate list_recaps(year, search, page, page_size), to: Recap, as: :list_for_admin
  defdelegate recap_stats(year), to: Recap, as: :stats
  defdelegate eligible_ids(year), to: Sessions, as: :list_voter_ids

  defdelegate cards(listens), to: BuildCards
  defdelegate demo_cards(), to: BuildCards

  defdelegate previews(cards), to: ResolvePreviews

  @doc "Tracks a viewer asked to hear, with their preview URL"
  defdelegate listen(tracks), to: ResolvePreviews

  @doc "The opening tracks of an album, with their preview URL"
  defdelegate listen_album(id), to: ResolvePreviews

  @doc "The Twitch profile picture of a user, or `nil`"
  defdelegate avatar(user), to: ResolveRooms

  defdelegate streamer_year(streamer, year), to: StreamerYear, as: :build
  defdelegate streamer_year_visible?(user), to: StreamerYear, as: :visible?
  defdelegate promoted_streamer_year(streamer), to: StreamerYear, as: :promoted
  defdelegate music_friday(streamer, year), to: MusicFriday, as: :build

  @doc "The year of the whole site: what all its streamers held (sessions and collections, admins left out), and what entered the discography."
  @spec community_year(integer()) :: %{sessions: integer(), collections: integer(), albums: integer(), artists: integer()}
  def community_year(year) do
    %{
      sessions: Sessions.count_streamer_sessions(year),
      collections: Collections.count_streamer_sessions(year),
      albums: Discography.count_albums_added(year),
      artists: Discography.count_artists_added(year)
    }
  end

  @doc "Whether the cards move on by themselves, from the `:autoplay` option of the Wrapped config (on by default)."
  @spec autoplay?() :: boolean()
  def autoplay?, do: Application.get_env(:premiere_ecoute, __MODULE__, []) |> Keyword.get(:autoplay, true)

  defdelegate viewed(recap, render \\ nil), to: TrackUsage
  defdelegate shared(recap, render \\ nil), to: TrackUsage
  defdelegate card_seen(user, play, index, cards, attrs), to: TrackUsage
  defdelegate usage(year), to: Usage, as: :of_year
end
