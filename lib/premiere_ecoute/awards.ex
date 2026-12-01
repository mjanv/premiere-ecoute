defmodule PremiereEcoute.Awards do
  @moduledoc """
  Awards context: the community album of the year.

  In December, a streamer opens a vote over the albums of the year: the albums of their listening sessions, plus albums picked outside of them. Each viewer ranks their top N, and the results are revealed at the Wrapped reveal. It gives a matured top of what the community kept from the year, next to the scores given on the spot during the sessions.

  Lifecycle: `:draft` (streamer curates nominees) → `:open` (viewers cast ballots) → `:closed` (results are public).
  """

  use PremiereEcouteCore.Context

  alias PremiereEcoute.Awards.Award
  alias PremiereEcoute.Awards.Ballot
  alias PremiereEcoute.Awards.Services.CastBallot
  alias PremiereEcoute.Awards.Services.Nominate
  alias PremiereEcoute.Awards.Services.Tally

  # Award
  defdelegate get_award(user, year), to: Award, as: :for_streamer
  defdelegate create_award(user, year), to: Award, as: :open_draft
  defdelegate update_award(award, attrs), to: Award, as: :update
  defdelegate change_award(award, attrs \\ %{}), to: Award, as: :changeset
  defdelegate open_award(award), to: Award, as: :open
  defdelegate close_award(award), to: Award, as: :close
  defdelegate accepting_ballots?(award), to: Award
  defdelegate revealed?(award), to: Award

  # Nominees
  defdelegate nominate_from_sessions(award, opts \\ []), to: Nominate, as: :from_sessions
  defdelegate nominate_outside(award, album), to: Nominate, as: :outside
  defdelegate remove_nominee(award, nominee_id), to: Nominate, as: :remove

  # Ballots
  defdelegate get_ballot(award, viewer), to: Ballot, as: :for_viewer
  defdelegate cast_ballot(award, viewer, picks), to: CastBallot, as: :cast
  defdelegate count_ballots(award), to: Ballot, as: :total

  # Results
  defdelegate results(award), to: Tally

  @doc "PubSub topic notified when a ballot is cast."
  @spec topic(Award.t()) :: String.t()
  def topic(%Award{id: id}), do: "award:#{id}"
end
