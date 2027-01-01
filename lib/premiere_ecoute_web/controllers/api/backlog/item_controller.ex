defmodule PremiereEcouteWeb.Api.Backlog.ItemController do
  @moduledoc """
  API controller for the backlog of the authenticated streamer: the albums to listen to on stream, released or not, and the day each is planned on.
  """

  use PremiereEcouteWeb, :controller
  use OpenApiSpex.ControllerSpecs

  alias OpenApiSpex.Schema
  alias PremiereEcoute.Sessions.Backlog.Services.BacklogItems
  alias PremiereEcouteWeb.Schemas

  plug :check_access

  tags(["Backlog"])
  security([%{"bearer" => []}])

  @id [id: [in: :path, description: "Backlog item ID", type: :integer, required: true]]
  @forbidden {"Not a streamer", "application/json", Schemas.ErrorResponse}
  @not_found {"Item not found, or of someone else", "application/json", Schemas.ErrorResponse}
  @invalid {"A value cannot be read: nothing was changed", "application/json", Schemas.ErrorResponse}
  @unauthorized "Missing or invalid Authorization header"

  operation(:index,
    summary: "List the backlog",
    description:
      "Returns the albums of the backlog, those planned first, by day. Without a state, those that were not listened to yet.",
    "x-role": ["streamer"],
    parameters: [
      state: [in: :query, description: "State", schema: %Schema{type: :string, enum: ["ready", "coming", "done"]}],
      planned_from: [in: :query, description: "Planned from this day on", schema: %Schema{type: :string, format: :date}],
      planned_to: [in: :query, description: "Planned until this day", schema: %Schema{type: :string, format: :date}]
    ],
    responses: [
      ok: {"Backlog", "application/json", Schemas.BacklogResponse},
      forbidden: @forbidden,
      unprocessable_entity: @invalid,
      unauthorized: @unauthorized
    ]
  )

  @doc "Returns the backlog."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, params), do: answer(conn, BacklogItems.list(user(conn), params))

  operation(:create,
    summary: "Add an album to the backlog",
    description:
      "Adds an album of Spotify, or one that is not released yet: its artist, and its title if it is known. It is planned on `planned_on` if it is given.",
    "x-role": ["streamer"],
    request_body: {"Album", "application/json", Schemas.BacklogItemRequest, required: true},
    responses: [
      created: {"Added item", "application/json", Schemas.BacklogItemResponse},
      forbidden: @forbidden,
      unprocessable_entity: @invalid,
      unauthorized: @unauthorized
    ]
  )

  @doc "Adds an album to the backlog."
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, params) do
    with {:ok, item} <- BacklogItems.add(user(conn), params) do
      {:ok, %{item: item}}
    end
    |> then(&answer(conn, &1, :created))
  end

  operation(:update,
    summary: "Change, plan or move an item",
    description:
      "Only the fields of the request are changed, and null clears one. `planned_on` plans the item on a day or moves it.",
    "x-role": ["streamer"],
    parameters: @id,
    request_body: {"Fields to change", "application/json", Schemas.BacklogItemRequest, required: true},
    responses: [
      ok: {"Changed item", "application/json", Schemas.BacklogItemResponse},
      forbidden: @forbidden,
      not_found: @not_found,
      unprocessable_entity: @invalid,
      unauthorized: @unauthorized
    ]
  )

  @doc "Changes an item."
  @spec update(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def update(conn, params) do
    with {:ok, id} <- id(params),
         {:ok, item} <- BacklogItems.update(user(conn), id, params) do
      {:ok, %{item: item}}
    end
    |> then(&answer(conn, &1))
  end

  operation(:delete,
    summary: "Remove an item",
    description: "Removes an item from the backlog, and from the planning.",
    "x-role": ["streamer"],
    parameters: @id,
    responses: [
      ok: {"Item removed", "application/json", Schemas.OkResponse},
      forbidden: @forbidden,
      not_found: @not_found,
      unauthorized: @unauthorized
    ]
  )

  @doc "Removes an item."
  @spec delete(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def delete(conn, params) do
    with {:ok, id} <- id(params),
         :ok <- BacklogItems.remove(user(conn), id) do
      {:ok, %{ok: true}}
    end
    |> then(&answer(conn, &1))
  end

  # `x-role` only filters the documentation
  defp check_access(conn, _opts) do
    case BacklogItems.access(user(conn)) do
      :ok -> conn
      {:error, :not_streamer} -> forbid(conn, "Streamer role required")
      {:error, :disabled} -> forbid(conn, "The backlog is not enabled for this account")
    end
  end

  defp forbid(conn, message), do: conn |> put_status(:forbidden) |> json(%{error: message}) |> halt()

  defp user(%{assigns: %{current_scope: %{user: user}}}), do: user

  defp id(%{"id" => text}) do
    case Integer.parse(text) do
      {id, ""} -> {:ok, id}
      _ -> {:error, :not_found}
    end
  end

  defp answer(conn, result, status \\ :ok)
  defp answer(conn, {:ok, body}, status), do: conn |> put_status(status) |> json(body)

  defp answer(conn, {:error, reason}, _status),
    do: conn |> put_status(status(reason)) |> json(%{error: BacklogItems.message(reason)})

  defp status(:not_found), do: :not_found
  defp status(_message), do: :unprocessable_entity
end
