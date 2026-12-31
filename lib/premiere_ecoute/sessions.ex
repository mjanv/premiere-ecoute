defmodule PremiereEcoute.Sessions do
  @moduledoc """
  Sessions context.

  Manages listening session lifecycle, vote processing via Broadway pipelines, and retrospective reports with historical views of albums and votes.
  """

  use PremiereEcouteCore.Context

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Collections.CollectionSession
  alias PremiereEcoute.Sessions.Chat.HashtagPipeline
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.Retrospective
  alias PremiereEcoute.Sessions.Scores
  alias PremiereEcoute.Sessions.Scores.Vote
  alias PremiereEcoute.Sessions.Services.Feed
  alias PremiereEcoute.Sessions.Services.ReplayVideo
  alias PremiereEcoute.Sessions.Workers.ForgetReplayWorker

  # Behaviour
  @doc "Publishes a chat message event for vote processing."
  @callback publish_message(map()) :: :ok

  # Listening session
  defdelegate create_session(attrs), to: ListeningSession, as: :create
  defdelegate start_session(session), to: ListeningSession, as: :start
  defdelegate stop_session(session), to: ListeningSession, as: :stop
  defdelegate next_track(session), to: ListeningSession
  defdelegate previous_track(session), to: ListeningSession
  defdelegate active_sessions(user), to: ListeningSession
  defdelegate upcoming_sessions(user), to: ListeningSession
  defdelegate stopped_sessions(user, limit \\ 10), to: ListeningSession
  defdelegate shared_sessions(user, limit \\ 20), to: ListeningSession
  defdelegate latest_shared_sessions(limit \\ 20), to: ListeningSession
  defdelegate viewer_averages(viewer_id, session_ids), to: Vote
  defdelegate recent_sessions(user, limit \\ 4), to: ListeningSession
  defdelegate count_stopped_sessions(user, year), to: ListeningSession
  defdelegate latest_albums(limit \\ 12), to: ListeningSession
  defdelegate upcoming_sessions_from_followed(user), to: ListeningSession
  defdelegate viewer_voted_sessions(twitch_user_id, limit \\ 12), to: ListeningSession
  defdelegate missed_sessions_from_followed(user, twitch_user_id, limit \\ 10), to: ListeningSession
  defdelegate followers_who_missed(session), to: ListeningSession
  defdelegate get_active_session(user), to: ListeningSession
  defdelegate current_session(user), to: ListeningSession
  defdelegate can_view_retrospective?(session, scope), to: ListeningSession
  defdelegate schedule_upload_checks(session_id), to: ReplayVideo
  defdelegate backfill_replay(session_id), to: ReplayVideo

  @doc "Renders the RSS feed XML of the non-private sessions of a user."
  @spec render_feed(User.t(), map()) :: String.t()
  def render_feed(%User{} = user, urls), do: Feed.render(user, shared_sessions(user), urls)

  @doc "Renders the RSS feed XML of the latest non-private sessions of every streamer."
  @spec render_feed(map()) :: String.t()
  def render_feed(urls), do: Feed.render(nil, latest_shared_sessions(), urls)

  @doc "Cleans the sessions of `user_id` after the replay `replay_id` was deleted from their settings."
  @spec forget_replay(integer(), String.t()) :: {:ok, Oban.Job.t()} | {:error, term()}
  def forget_replay(user_id, replay_id), do: ForgetReplayWorker.start(%{user_id: user_id, replay_id: replay_id})
  defdelegate skip_upload(session_id, replay_id), to: ReplayVideo
  defdelegate unskip_upload(session_id, replay_id), to: ReplayVideo
  defdelegate retry_upload(session_id, replay_id), to: ReplayVideo
  defdelegate check_upload_now(session_id, replay_id), to: ReplayVideo
  defdelegate attach_upload(session_id, replay_id, url), to: ReplayVideo
  defdelegate unmark_upload(session_id, replay_id), to: ReplayVideo

  @doc "Publishes chat message event to Broadway pipeline for vote processing"
  @spec publish_message(map()) :: :ok
  def publish_message(event) do
    PremiereEcouteCore.publish(Scores.MessagePipeline, event)
    PremiereEcouteCore.publish(CollectionSession.MessagePipeline, event)
    PremiereEcouteCore.publish(HashtagPipeline, event)
  end

  @doc "Publishes poll event to Broadway pipeline for vote processing"
  @spec publish_poll(map()) :: :ok
  def publish_poll(event), do: PremiereEcouteCore.publish(Scores.PollPipeline, event)

  # Votes
  @doc "Retrieves all votes cast by viewer, none without a linked Twitch account"
  @spec viewer_votes(User.t()) :: list(Scores.Vote.t())
  def viewer_votes(%User{twitch: nil}), do: []
  def viewer_votes(user), do: Scores.Vote.all(where: [viewer_id: user.twitch.user_id])

  @doc "Counts all votes cast by a viewer, none without a linked Twitch account"
  @spec count_viewer_votes(User.t()) :: integer()
  def count_viewer_votes(%User{twitch: nil}), do: 0
  def count_viewer_votes(%User{twitch: twitch}), do: Scores.Vote.count_for_viewer(twitch.user_id)

  defdelegate create_vote(vote), to: Scores.Vote, as: :create
  defdelegate get_track_votes_for_user(track_ids, viewer_id), to: Scores.Vote, as: :for_tracks_and_viewer
  defdelegate has_voted?(session, user), to: Scores.PostSessionVote, as: :has_voted?
  defdelegate submit_post_votes(session, viewer_id, votes), to: Scores.PostSessionVote, as: :submit
  defdelegate submit_post_album_vote(session, viewer, value), to: Scores.PostSessionVote, as: :submit_album

  # Retrospective
  defdelegate get_viewer_votes_by_year(user, year, source), to: Retrospective.History
  defdelegate list_voter_ids(year), to: Retrospective.History
  defdelegate list_guest_voters(year), to: Retrospective.History
  defdelegate last_vote_at(viewer_id, year), to: Retrospective.History
  defdelegate last_vote_at(user), to: Retrospective.History
  defdelegate last_session_at(user), to: Retrospective.History
  defdelegate count_sessions_by_year(streamer, year), to: Retrospective.History
  defdelegate count_streamer_sessions(year), to: Retrospective.History
  defdelegate list_sessions_by_year(streamer, year), to: Retrospective.History
  defdelegate count_chat_votes_by_year(streamer, year), to: Retrospective.History
  defdelegate count_votes_by_session(streamer, year), to: Retrospective.History
  defdelegate chat_track_scores_by_session(streamer, year), to: Retrospective.History
  defdelegate get_reports(session_ids), to: Retrospective.Report, as: :list_for_sessions
  defdelegate get_albums_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_singles_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_playlists_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_clips_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_votes_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_single_votes_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_playlist_votes_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_clip_votes_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_top_tracks_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_top_singles_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_top_playlist_tracks_by_period(user, period, opts \\ %{}), to: Retrospective.History
  defdelegate get_album_session_details(session_id), to: Retrospective.History
  defdelegate get_single_session_details(session_id), to: Retrospective.History
  defdelegate get_playlist_session_details(session_id), to: Retrospective.History
end
