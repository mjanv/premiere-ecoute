defmodule PremiereEcouteWeb.Mcp.Components.Backlog do
  @moduledoc """
  What the tools of the backlog share: who can use them, and how they answer.
  """

  alias Hermes.Server.Frame
  alias Hermes.Server.Response
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Sessions.Backlog.Services.BacklogItems

  @doc "Answers with the result of an action on the backlog of the current user, or with its error."
  @spec reply(Frame.t(), (User.t() -> {:ok, map()} | {:error, term()})) :: {:reply, Response.t(), Frame.t()}
  def reply(%{assigns: %{current_user: user}} = frame, action) do
    response =
      with :ok <- BacklogItems.access(user),
           {:ok, result} <- action.(user) do
        Response.json(Response.tool(), result)
      else
        {:error, :not_streamer} -> Response.error(Response.tool(), "Forbidden: admin or streamer role required.")
        {:error, :disabled} -> Response.error(Response.tool(), "Forbidden: the backlog is not enabled for this account.")
        {:error, reason} -> Response.error(Response.tool(), BacklogItems.message(reason))
      end

    {:reply, response, frame}
  end

  @doc "The fields that were given, by name."
  @spec fields(map()) :: BacklogItems.params()
  def fields(params), do: Map.new(params, fn {key, value} -> {to_string(key), value} end)
end
