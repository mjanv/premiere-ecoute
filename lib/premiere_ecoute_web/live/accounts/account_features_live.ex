defmodule PremiereEcouteWeb.Accounts.AccountFeaturesLive do
  @moduledoc """
  Feature settings LiveView.

  Streamers and admins see all sections (overlay, chat commands, radio, Stream Deck).
  Viewers see only the Stream Deck section.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Accounts
  alias PremiereEcoute.Accounts.User.Profile
  alias PremiereEcouteCore.FeatureFlag

  @impl true
  def mount(params, _session, socket) do
    current_user = socket.assigns.current_scope && socket.assigns.current_scope.user

    if is_nil(current_user) or current_user.role not in [:viewer, :streamer, :admin] do
      {:ok, push_navigate(socket, to: ~p"/users/account")}
    else
      streamer_features? = current_user.role in [:streamer, :admin]
      agenda? = FeatureFlag.enabled?(:agenda, for: current_user)

      profile_form =
        if streamer_features? do
          current_user.profile |> Profile.changeset() |> to_form()
        end

      {:ok,
       socket
       |> assign(current_user: current_user, profile_form: profile_form)
       |> assign(:streamer_features?, streamer_features?)
       |> assign(:agenda?, agenda?)
       |> assign(:overlay_score_type, overlay_type(params["overlay"], agenda?))}
    end
  end

  @impl true
  def handle_event("change_overlay_score_type", %{"score_type" => score_type}, socket) do
    {:noreply, assign(socket, :overlay_score_type, score_type)}
  end

  @impl true
  def handle_event("validate_profile", %{"profile" => profile_params}, socket) do
    profile_form =
      socket.assigns.current_user.profile
      |> Profile.changeset(profile_params)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, :profile_form, profile_form)}
  end

  @impl true
  def handle_event("save_profile", %{"profile" => profile_params}, socket) do
    case Accounts.User.edit_user_profile(socket.assigns.current_user, profile_params) do
      {:ok, updated_user} ->
        socket
        |> assign(:current_user, updated_user)
        |> assign(:profile_form, updated_user.profile |> Profile.changeset() |> to_form())
        |> put_flash(:info, "Settings saved")
        |> then(fn socket -> {:noreply, socket} end)

      {:error, changeset} ->
        socket
        |> assign(:profile_form, to_form(changeset))
        |> put_flash(:error, "Failed to save settings")
        |> then(fn socket -> {:noreply, socket} end)
    end
  end

  attr :field, Phoenix.HTML.FormField, required: true

  defp field_errors(assigns) do
    ~H"""
    <p
      :for={msg <- if(used_input?(@field), do: Enum.map(@field.errors, &translate_error/1), else: [])}
      class="mt-1 text-xs text-red-400"
    >
      {msg}
    </p>
    """
  end

  defp saved_channels(user), do: Profile.get(user, [:video_settings, :channels], []) || []

  # The overlay picked on arrival, from ?overlay= (the agenda links here with it), else the streamer score.
  @overlay_types ~w(streamer viewer both player votes collections hashtags clip)
  defp overlay_type("agenda", true), do: "agenda"
  defp overlay_type(type, _agenda?) when type in @overlay_types, do: type
  defp overlay_type(_type, _agenda?), do: "streamer"

  defp overlay_url(username, "collections") do
    "#{PremiereEcouteWeb.Endpoint.url()}/collections/overlay/#{username}"
  end

  defp overlay_url(username, "hashtags") do
    "#{PremiereEcouteWeb.Endpoint.url()}/chat/overlay/#{username}"
  end

  defp overlay_url(username, "agenda") do
    "#{PremiereEcouteWeb.Endpoint.url()}/agenda/overlay/#{username}"
  end

  defp overlay_url(username, "clip") do
    "#{PremiereEcouteWeb.Endpoint.url()}/sessions/overlay/#{username}/clip"
  end

  defp overlay_url(username, score_type) do
    "#{PremiereEcouteWeb.Endpoint.url()}/sessions/overlay/#{username}?score=#{score_type}"
  end

  defp obs_size_hint("streamer"), do: "300 × 300"
  defp obs_size_hint("viewer"), do: "300 × 300"
  defp obs_size_hint("both"), do: "600 × 300"
  defp obs_size_hint("player"), do: "1200 × 240"
  defp obs_size_hint("votes"), do: "800 × 240"
  defp obs_size_hint("collections"), do: "800 × 600"
  defp obs_size_hint("hashtags"), do: "1920 × 100"
  defp obs_size_hint("clip"), do: "1920 × 1080"
  defp obs_size_hint("agenda"), do: "440 × 600"
  defp obs_size_hint(_), do: "300 × 300"
end
