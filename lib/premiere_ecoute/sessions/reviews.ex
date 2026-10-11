defmodule PremiereEcoute.Sessions.Reviews do
  @moduledoc """
  Context for managing written reviews on listening sessions and albums.

  A review can be linked to a listening session, an album, or both (when written
  in the context of a session retrospective). One review per user per session and
  one review per user per album are enforced.
  """

  import Ecto.Query

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Sessions.ListeningSession.Review
  alias PremiereEcoute.Sessions.ListeningSession.ReviewLike

  @doc """
  Returns the most recent reviews written by a user, preloading album, ordered by insertion date descending.
  """
  @spec list_for_user(integer(), integer()) :: [Review.t()]
  def list_for_user(user_id, limit \\ 10) do
    Review
    |> from(as: :review)
    |> where([r], r.user_id == ^user_id)
    |> order_by([r], desc: r.inserted_at)
    |> limit(^limit)
    |> with_likes_count()
    |> preload(:album)
    |> Repo.all()
  end

  @doc """
  Returns all reviews for a session, preloading the associated user, ordered streamer-first then by insertion date.
  """
  @spec list_for_session(integer()) :: [Review.t()]
  def list_for_session(session_id) do
    Review
    |> from(as: :review)
    |> where([r], r.session_id == ^session_id)
    |> order_by([r], [fragment("CASE WHEN ? = 'streamer' THEN 0 ELSE 1 END", r.role), asc: r.inserted_at])
    |> with_likes_count()
    |> preload(:user)
    |> Repo.all()
  end

  @doc """
  Returns all reviews for an album, preloading the associated user, ordered by insertion date.
  """
  @spec list_for_album(integer()) :: [Review.t()]
  def list_for_album(album_id) do
    Review
    |> from(as: :review)
    |> where([r], r.album_id == ^album_id)
    |> order_by([r], asc: r.inserted_at)
    |> with_likes_count()
    |> preload([:user, session: [user: :twitch]])
    |> Repo.all()
  end

  @doc """
  Returns the total number of reviews written by a user.
  """
  @spec count_for_user(integer()) :: integer()
  def count_for_user(user_id) do
    Review
    |> where([r], r.user_id == ^user_id)
    |> Repo.aggregate(:count)
  end

  @doc """
  Returns a map of %{album_id => count} for the given list of album IDs.
  """
  @spec count_by_album([integer()]) :: %{integer() => integer()}
  def count_by_album([]), do: %{}

  def count_by_album(album_ids) do
    Review
    |> where([r], r.album_id in ^album_ids)
    |> group_by([r], r.album_id)
    |> select([r], {r.album_id, count(r.id)})
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Returns the review written by a user for a given session, or nil if none exists.
  """
  @spec get_for_user_and_session(integer(), integer()) :: Review.t() | nil
  def get_for_user_and_session(session_id, user_id) do
    Repo.get_by(Review, session_id: session_id, user_id: user_id)
  end

  @doc """
  Returns the review written by a user for a given album, or nil if none exists.
  """
  @spec get_for_user_and_album(integer(), integer()) :: Review.t() | nil
  def get_for_user_and_album(album_id, user_id) do
    Repo.get_by(Review, album_id: album_id, user_id: user_id)
  end

  @doc """
  Creates a new review by a user.

  `attrs` holds content fields. `links` holds the server-trusted `role`, `session_id` and
  `album_id` (at least one of the two ids is required). When `links` is omitted (server-side
  callers only), those three keys are read from `attrs` instead; with explicit `links`, they are
  dropped from `attrs`, so client params can be passed as `attrs` safely.
  One review per user per session and one review per user per album are enforced.

  Returns `{:ok, review}` on success or `{:error, changeset}` on failure.
  """
  @spec create(User.t(), map(), map() | nil) :: {:ok, Review.t()} | {:error, Ecto.Changeset.t()}
  def create(%User{id: user_id}, attrs, links \\ nil) do
    {attrs, links} = split_links(attrs, links)

    %Review{}
    |> Review.changeset(attrs)
    |> Review.internal_changeset(Map.put(links, :user_id, user_id))
    |> Repo.insert()
  end

  @doc """
  Updates an existing review.

  `attrs` holds content fields only: `user_id`, `session_id`, `album_id` and `role` in it are
  ignored. Server-trusted `role`, `session_id` and `album_id` go through `links`.

  Returns `{:ok, review}` on success or `{:error, changeset}` on failure.
  """
  @spec update(Review.t(), map(), map()) :: {:ok, Review.t()} | {:error, Ecto.Changeset.t()}
  def update(%Review{} = review, attrs, links \\ %{}) do
    review
    |> Review.changeset(attrs)
    |> Review.internal_changeset(Map.take(links, [:role, :session_id, :album_id]))
    |> Repo.update()
  end

  @doc """
  Deletes a review, only if it belongs to the given user.

  Returns `{:ok, review}` on success or `{:error, :not_found}` if the review does not belong to the user.
  """
  @spec delete(integer(), User.t()) :: {:ok, Review.t()} | {:error, :not_found}
  def delete(review_id, %User{id: user_id}) do
    case Repo.get_by(Review, id: review_id, user_id: user_id) do
      nil -> {:error, :not_found}
      review -> Repo.delete(review)
    end
  end

  defp split_links(attrs, nil) do
    attrs = Map.new(attrs, fn {k, v} -> {to_string(k), v} end)

    links =
      for {key, name} <- [role: "role", session_id: "session_id", album_id: "album_id"],
          Map.has_key?(attrs, name),
          into: %{},
          do: {key, attrs[name]}

    {attrs, links |> Map.update(:role, nil, &to_role/1) |> reject_nil_role()}
  end

  defp split_links(attrs, links), do: {attrs, Map.take(links, [:role, :session_id, :album_id])}

  defp to_role(role) when role in [:streamer, :viewer], do: role
  defp to_role("streamer"), do: :streamer
  defp to_role("viewer"), do: :viewer
  defp to_role(_), do: nil

  defp reject_nil_role(%{role: nil} = links), do: Map.delete(links, :role)
  defp reject_nil_role(links), do: links

  defp with_likes_count(query) do
    subquery =
      ReviewLike
      |> where([l], l.review_id == parent_as(:review).id)
      |> select([l], count(l.id))

    select_merge(query, [r], %{likes_count: subquery(subquery)})
  end
end
