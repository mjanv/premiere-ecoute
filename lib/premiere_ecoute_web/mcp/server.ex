defmodule PremiereEcouteWeb.Mcp.Server do
  @moduledoc false

  alias Boruta.Oauth.Authorization.AccessToken
  alias Hermes.MCP.Error
  alias Hermes.Server.Handlers
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Accounts.User.Token
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Telemetry.McpMetrics
  alias PremiereEcouteWeb.Mcp.Components

  use Hermes.Server,
    name: "premiere-ecoute",
    version: "1.0.0",
    capabilities: [:tools, :resources, :prompts]

  component(Components.Profile)
  component(Components.Discography.Search.Album, name: "search_albums")
  component(Components.Discography.Search.Single, name: "search_singles")
  component(Components.Discography.Search.Artist, name: "search_artists")
  component(Components.Discography.Get.Album, name: "get_album")
  component(Components.Wantlist.List)
  component(Components.Wantlist.Add, name: "add_wantlist_item")
  component(Components.Wantlist.Remove, name: "remove_wantlist_item")
  component(Components.Wantlist.SaveCurrentTrack, name: "save_current_track")
  component(Components.Prompts.AlbumReview)
  component(Components.Sessions.Active)
  component(Components.Sessions.Search, name: "search_sessions")
  component(Components.Sessions.Get, name: "get_session")
  component(Components.Backlog.List, name: "list_backlog")
  component(Components.Backlog.Add, name: "add_backlog_item")
  component(Components.Backlog.Update, name: "update_backlog_item")
  component(Components.Backlog.Remove, name: "remove_backlog_item")
  component(Components.Radio.GetTracks, name: "get_radio_tracks")
  component(Components.Radio.SaveTracks, name: "save_radio_tracks")

  # tools/list, prompts/list, resources/list and similar discovery calls stay
  # unauthenticated so claude.ai can display the connector's capabilities before OAuth completes;
  # only calls that actually execute something require an authenticated current_user.
  #
  # current_user must only come from conn.assigns (set by Plugs.McpAuth), which Hermes merges into
  # the frame on every request. One frame is shared by all sessions of this process, so anything
  # stored in it from a callback such as init/2 would be seen by the other users. The
  # fallback clause for every other method is injected by Hermes.Server's @before_compile hook
  # (def handle_request(%{} = request, frame), do: Handlers.handle(...)) — do not redefine it here.
  @impl true
  def handle_request(%{"method" => method} = request, frame)
      when method in ["tools/call", "prompts/get", "resources/read"] do
    started_at = System.monotonic_time()
    name = component_name(method, request["params"])
    record = &McpMetrics.request(method, name, &1, elapsed_ms(started_at))

    try do
      case frame.assigns[:current_user] do
        %User{} -> Handlers.handle(request, __MODULE__, frame)
        _ -> {:error, Error.execution("Unauthorized"), frame}
      end
    catch
      kind, reason ->
        record.(:exception)
        :erlang.raise(kind, reason, __STACKTRACE__)
    else
      result ->
        record.(outcome(result, frame))
        result
    end
  end

  # Hermes.Server.Handlers.handle/3 specifies a %Response{} where it returns a plain map.
  @dialyzer {:nowarn_function, outcome: 2}
  defp outcome(_result, %{assigns: assigns}) when not is_map_key(assigns, :current_user), do: :unauthorized
  defp outcome({:reply, %{"isError" => true}, _frame}, _), do: :tool_error
  defp outcome({:reply, _response, _frame}, _), do: :ok
  defp outcome(_error, _), do: :error

  # The name is a metric label: only the names of our components, whatever the client sends.
  defp component_name("tools/call", %{"name" => name}), do: known(__components__(:tool), :name, name)
  defp component_name("prompts/get", %{"name" => name}), do: known(__components__(:prompt), :name, name)
  defp component_name("resources/read", %{"uri" => uri}), do: known(__components__(:resource), :uri, uri)
  defp component_name(_method, _params), do: "unknown"

  defp known(components, key, value) do
    if Enum.any?(components, &(Map.get(&1, key) == value)), do: value, else: "unknown"
  end

  defp elapsed_ms(started_at),
    do: System.convert_time_unit(System.monotonic_time() - started_at, :native, :millisecond)

  @doc false
  @spec authenticate([String.t()] | String.t() | nil, [String.t()] | String.t() | nil) ::
          {:ok, User.t()} | :error
  def authenticate(api_key, authorization) do
    with nil <- by_api_key(header_value(api_key)) do
      by_bearer_token(header_value(authorization))
    end
  end

  # Plug.Conn.get_req_header/2 returns a list; Hermes.Server.Frame.get_req_header/2 returns the
  # raw string directly. Normalize both callers' shapes to a single string here.
  defp header_value([]), do: nil
  defp header_value([value | _]), do: value
  defp header_value(value), do: value

  defp by_api_key(api_key) do
    case api_key && Token.get_user_by_api_token(api_key) do
      {user, _inserted_at} -> {:ok, user}
      _ -> nil
    end
  end

  # OAuth path for browser-based connectors (e.g. claude.ai) registered via
  # PremiereEcouteWeb.Oauth.RegistrationController; `sub` is the user id set in ResourceOwners.
  defp by_bearer_token(authorization) do
    with "Bearer " <> token <- authorization,
         {:ok, %{sub: sub, scope: scope}} <- AccessToken.authorize(value: token),
         true <- "mcp" in String.split(scope, " ", trim: true),
         %User{} = user <- Repo.get(User, sub) do
      {:ok, User.preload(user)}
    else
      _ -> :error
    end
  end
end
