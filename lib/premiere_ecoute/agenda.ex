defmodule PremiereEcoute.Agenda do
  @moduledoc """
  Global, collaborative agenda of concert ticket sales and presales.

  Anyone logged in adds a sale; only its creator edits, cancels, deletes or reverts it. Everyone reads.
  """

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Agenda.Bookmark
  alias PremiereEcoute.Agenda.Lifecycle
  alias PremiereEcoute.Agenda.Sale
  alias PremiereEcoute.Events.SaleCreated
  alias PremiereEcoute.Events.SaleDeleted
  alias PremiereEcoute.Events.SaleReverted
  alias PremiereEcoute.Events.SaleUpdated
  alias PremiereEcoute.Events.Store
  alias PremiereEcoute.Repo

  @tracked [:timezone, :artists, :shows, :phases]

  @doc "Creates a sale owned by `user` and records `SaleCreated`."
  @spec create_sale(User.t(), map()) :: {:ok, Sale.t()} | {:error, Ecto.Changeset.t()}
  def create_sale(%User{id: user_id}, attrs) do
    %Sale{user_id: user_id}
    |> Sale.changeset(attrs)
    |> Repo.insert()
    |> Store.ok("sale", fn sale -> %SaleCreated{id: sale.id, user_id: user_id, sale: sale} end)
  end

  @doc "Updates a sale. Only its creator may."
  @spec update_sale(User.t(), Sale.t(), map()) :: {:ok, Sale.t()} | {:error, :forbidden | Ecto.Changeset.t()}
  def update_sale(%User{id: user_id}, %Sale{user_id: user_id} = sale, attrs) do
    change(sale, attrs, &%SaleUpdated{id: sale.id, user_id: user_id, changes: &1})
  end

  def update_sale(%User{}, %Sale{}, _attrs), do: {:error, :forbidden}

  @doc "Cancels every phase of a sale, recorded as an update. Only its creator may."
  @spec cancel_sale(User.t(), Sale.t()) :: {:ok, Sale.t()} | {:error, :forbidden | Ecto.Changeset.t()}
  def cancel_sale(user, sale) do
    phases = Enum.map(sale.phases, &(&1 |> Map.from_struct() |> Map.put(:status, :cancelled)))
    update_sale(user, sale, %{phases: phases})
  end

  @doc "Soft-deletes a sale: it leaves the agenda and bookmark lists. Only its creator may."
  @spec delete_sale(User.t(), Sale.t()) :: {:ok, Sale.t()} | {:error, :forbidden | Ecto.Changeset.t()}
  def delete_sale(%User{id: user_id}, %Sale{user_id: user_id} = sale) do
    sale
    |> Ecto.Changeset.change(deleted_at: DateTime.utc_now(:second))
    |> Repo.update()
    |> Store.ok("sale", fn _ -> %SaleDeleted{id: sale.id, user_id: user_id} end)
  end

  def delete_sale(%User{}, %Sale{}), do: {:error, :forbidden}

  @doc """
  Undoes the latest event of a sale that is not itself a revert nor already undone, so repeating it steps further
  back. Reverting a deletion restores the sale. Only its creator may.
  """
  @spec revert_sale(User.t(), Sale.t()) ::
          {:ok, Sale.t()} | {:error, :forbidden | :nothing_to_revert | Ecto.Changeset.t()}
  def revert_sale(%User{id: user_id}, %Sale{user_id: user_id} = sale) do
    reverted = fn event_id -> %SaleReverted{id: sale.id, user_id: user_id, event_id: event_id} end

    case revertable(sale) do
      %{data: %SaleUpdated{changes: changes}, event_id: event_id} ->
        attrs = Map.new(changes, fn {field, [old, _new]} -> {field, old} end)
        change(sale, attrs, fn _ -> reverted.(event_id) end)

      %{data: %SaleDeleted{}, event_id: event_id} ->
        sale
        |> Ecto.Changeset.change(deleted_at: nil)
        |> Repo.update()
        |> Store.ok("sale", fn _ -> reverted.(event_id) end)

      _ ->
        {:error, :nothing_to_revert}
    end
  end

  def revert_sale(%User{}, %Sale{}), do: {:error, :forbidden}

  @doc "Events of a sale, oldest first, as recorded events (who, when, what)."
  @spec history(Sale.t()) :: [EventStore.RecordedEvent.t()]
  def history(%Sale{id: id}), do: Store.read("sale-#{id}", :raw)

  @doc "Fetches a sale by id, `nil` when deleted."
  @spec get_sale(integer()) :: Sale.t() | nil
  def get_sale(id), do: Sale.get_visible(id)

  @doc """
  Fetches a sale for a viewer, with its creator loaded. A deleted sale is returned to its creator only, so they can
  restore it.
  """
  @spec get_sale(integer() | String.t(), User.t() | nil) :: Sale.t() | nil
  def get_sale(id, viewer) do
    case Repo.get(Sale, id) do
      %Sale{deleted_at: nil} = sale -> Repo.preload(sale, :user)
      %Sale{user_id: user_id} = sale when is_struct(viewer, User) and viewer.id == user_id -> Repo.preload(sale, :user)
      _ -> nil
    end
  end

  @hidden [:closed, :cancelled]
  @order [:open, :upcoming, :announced, :closed, :cancelled]

  @doc """
  Lists sales: open ones first, then upcoming ones by next opening, then announced ones.

  Closed and cancelled sales only show when `filters.state` asks for them.
  """
  @spec list_sales(map(), DateTime.t()) :: [Sale.t()]
  def list_sales(filters \\ %{}, now \\ DateTime.utc_now()) do
    Sale.list_visible()
    |> with_states(now)
    |> Enum.filter(fn {_, state} -> if filters[:state], do: state == filters[:state], else: state not in @hidden end)
    |> Enum.map(fn {sale, _} -> sale end)
  end

  @doc """
  Phase openings in `[from, to)`, soonest first, for a calendar. Cancelled and undated phases are left out.
  """
  @spec openings(DateTime.t(), DateTime.t()) :: [%{sale: Sale.t(), phase: Sale.Phase.t(), at: DateTime.t()}]
  def openings(from, to) do
    for sale <- Sale.list_visible(),
        %{opens_at: %DateTime{} = at, status: status} = phase <- sale.phases,
        status != :cancelled,
        DateTime.compare(at, from) != :lt and DateTime.before?(at, to) do
      %{sale: sale, phase: phase, at: at}
    end
    |> Enum.sort_by(&{DateTime.to_unix(&1.at), &1.sale.id})
  end

  @doc """
  Phase openings in `[from, to)` that are still upcoming or open at `now`, soonest first: what a stream overlay
  shows.
  """
  @spec live_openings(DateTime.t(), DateTime.t(), DateTime.t()) :: [
          %{sale: Sale.t(), phase: Sale.Phase.t(), at: DateTime.t()}
        ]
  def live_openings(from, to, now) do
    for %{sale: sale, phase: phase} = opening <- openings(from, to),
        Lifecycle.phase_state(sale, phase, now) in [:upcoming, :open],
        do: opening
  end

  @doc "Phases with no date yet, with their sale, for sales that are not deleted."
  @spec announced() :: [%{sale: Sale.t(), phase: Sale.Phase.t()}]
  def announced do
    for sale <- Sale.list_visible(), %{opens_at: nil, status: :announced} = phase <- sale.phases do
      %{sale: sale, phase: phase}
    end
  end

  @doc "Bookmarks a sale. Bookmarking twice keeps one bookmark."
  @spec bookmark(User.t(), Sale.t()) :: {:ok, Bookmark.t()} | {:error, Ecto.Changeset.t()}
  def bookmark(%User{id: user_id}, %Sale{id: sale_id}), do: Bookmark.create_if_not_exists(%{user_id: user_id, sale_id: sale_id})

  @doc "Whether the user bookmarked the sale."
  @spec bookmarked?(User.t() | nil, Sale.t()) :: boolean()
  def bookmarked?(%User{id: user_id}, %Sale{id: sale_id}), do: Bookmark.exists?(%Bookmark{user_id: user_id, sale_id: sale_id})
  def bookmarked?(nil, %Sale{}), do: false

  @doc "Ids of the sales the user bookmarked, to mark them in lists and calendars."
  @spec bookmarked_sale_ids(User.t() | nil) :: MapSet.t(integer())
  def bookmarked_sale_ids(%User{id: user_id}), do: Bookmark.sale_ids(user_id)
  def bookmarked_sale_ids(nil), do: MapSet.new()

  @doc "Removes a bookmark."
  @spec unbookmark(User.t(), Sale.t()) :: {:ok, non_neg_integer()}
  def unbookmark(%User{id: user_id}, %Sale{id: sale_id}), do: Bookmark.remove(user_id, sale_id)

  @doc """
  The user's bookmarked sales grouped by state, in agenda order: open, upcoming by next opening, announced,
  then closed and cancelled together. Deleted sales are left out until restored.
  """
  @spec list_bookmarks(User.t(), DateTime.t()) :: [{:open | :upcoming | :announced | :closed, [Sale.t()]}]
  def list_bookmarks(%User{id: user_id}, now \\ DateTime.utc_now()) do
    sales = user_id |> Bookmark.sales() |> with_states(now)

    for group <- [:open, :upcoming, :announced, :closed] do
      {group, for({sale, state} <- sales, group(state) == group, do: sale)}
    end
  end

  defp group(:cancelled), do: :closed
  defp group(state), do: state

  # Pairs each sale with its state, in agenda order.
  defp with_states(sales, now) do
    sales
    |> Enum.map(&{&1, Lifecycle.sale_state(&1, now)})
    |> Enum.sort_by(fn {sale, state} -> {rank(state), unix(Lifecycle.next_opening(sale, now)), sale.id} end)
  end

  defp rank(state), do: Enum.find_index(@order, &(&1 == state))
  defp unix(nil), do: :infinity
  defp unix(datetime), do: DateTime.to_unix(datetime)

  defdelegate phase_state(sale, phase, now), to: Lifecycle
  defdelegate sale_state(sale, now), to: Lifecycle
  defdelegate current_phase(sale, now), to: Lifecycle
  defdelegate closes_at(sale, phase), to: Lifecycle
  defdelegate ordered_phases(sale), to: Lifecycle

  # Applies attrs; writes and records `event.(changes)` only when a tracked field moves.
  defp change(sale, attrs, event) do
    changeset = Sale.changeset(sale, attrs)

    case diff(sale, Ecto.Changeset.apply_changes(changeset)) do
      changes when changes == %{} ->
        {:ok, sale}

      changes ->
        changeset
        |> Repo.update()
        |> Store.ok("sale", fn _ -> event.(changes) end)
    end
  end

  defp revertable(sale) do
    sale
    |> history()
    |> Enum.reverse()
    |> Enum.reduce_while(MapSet.new(), fn
      %{data: %SaleReverted{event_id: undone}}, undone_ids ->
        {:cont, MapSet.put(undone_ids, undone)}

      %{event_id: id} = event, undone_ids ->
        if MapSet.member?(undone_ids, id), do: {:cont, undone_ids}, else: {:halt, event}
    end)
  end

  defp diff(old, new) do
    for field <- @tracked, Map.get(old, field) != Map.get(new, field), into: %{} do
      {field, [Map.get(old, field), Map.get(new, field)]}
    end
  end
end
