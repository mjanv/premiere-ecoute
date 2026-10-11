defmodule PremiereEcoute.Discography.Services.Enrichment do
  @moduledoc """
  Shared helpers for the album and artist enrichment services.

  Each lookup yields a `t:result/0`: `{:found, value}` for a validated hit, `:not_found` when the provider answered without a usable hit, and `:skip` when the lookup failed (rate limit, 5xx, timeout) and nothing must be recorded.
  """

  alias PremiereEcouteCore.Search

  @type result :: {:found, term()} | :not_found | :skip

  @doc """
  Merges lookup results into stored provider IDs.

  A key is filled only when it is absent or nil. A non-nil stored ID is never replaced, neither by another ID nor by nil. `:not_found` records nil for an absent key, `:skip` leaves the map untouched.
  """
  @spec merge_ids(map(), %{atom() => result()}) :: map()
  def merge_ids(existing, results) do
    Enum.reduce(results, existing, fn
      {_key, :skip}, acc -> acc
      {key, :not_found}, acc -> Map.put_new(acc, key, nil)
      {key, {:found, value}}, acc -> if is_nil(Map.get(acc, key)), do: Map.put(acc, key, value), else: acc
    end)
  end

  @doc """
  Merges lookup results into stored external links.

  A freshly found link replaces the stored one. `:not_found` records nil only for an absent key and `:skip` leaves the map untouched, so a stored link is never erased.
  """
  @spec merge_links(map(), %{atom() => result()}) :: map()
  def merge_links(existing, results) do
    Enum.reduce(results, existing, fn
      {_key, :skip}, acc -> acc
      {key, :not_found}, acc -> Map.put_new(acc, key, nil)
      {key, {:found, value}}, acc -> Map.put(acc, key, value)
    end)
  end

  @doc """
  Checks that a search hit is similar enough to the expected text on a field.

  Uses `PremiereEcouteCore.Search.filter/4` (Jaro distance). A hit without a value for the field cannot be validated and is accepted, as is an empty expected text.
  """
  @spec similar?(map(), atom(), String.t() | nil) :: boolean()
  def similar?(hit, field, expected) do
    case Map.get(hit, field) do
      value when is_binary(value) and is_binary(expected) and expected != "" -> Search.filter([hit], expected, [field]) != []
      _ -> true
    end
  end
end
