defmodule PremiereEcouteWeb.Twitch.HistoryLive do
  @moduledoc """
  Landing page for uploading Twitch history data.

  Authenticated page where users can drop a Twitch data export zip file (max 100 MB).
  The file is stored under a server-generated UUID in the user's own directory, then the user is redirected to a view page.
  """

  use PremiereEcouteWeb, :live_view

  import PremiereEcouteWeb.Twitch.History.HistoryComponents

  alias PremiereEcoute.Twitch.History

  @impl true
  def mount(_params, _session, socket) do
    socket
    |> allow_upload(:request, accept: ~w(.zip), max_file_size: History.max_file_size(), max_entries: 1)
    |> assign(:upload_error, nil)
    |> then(fn socket -> {:ok, socket} end)
  end

  @impl true
  def handle_params(_params, _url, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("cancel-upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :request, ref)}
  end

  @impl true
  def handle_event("save", _params, socket) do
    user_id = socket.assigns.current_scope.user.id

    socket
    |> consume_uploaded_entries(:request, fn %{path: path}, _entry ->
      case History.read(path) do
        %History{} ->
          case History.store(user_id, path) do
            {:ok, id} -> {:ok, id}
            {:error, _reason} -> {:ok, nil}
          end

        _ ->
          File.rm(path)
          {:ok, nil}
      end
    end)
    |> case do
      [id] when is_binary(id) -> {:noreply, push_navigate(socket, to: ~p"/twitch/history/#{id}")}
      [nil] -> {:noreply, assign(socket, upload_error: gettext("This file is not an export from Twitch."))}
      [] -> {:noreply, assign(socket, upload_error: gettext("The file could not be sent."))}
    end
  end

  @impl true
  def handle_event("validate", _params, socket) do
    socket.assigns.uploads.request
    |> Map.get(:entries)
    |> List.first()
    |> case do
      nil ->
        assign(socket, :upload_error, nil)

      entry ->
        socket.assigns.uploads.request
        |> upload_errors(entry)
        |> case do
          [] ->
            assign(socket, :upload_error, nil)

          errors ->
            Enum.reduce(errors, socket, fn error, socket ->
              assign(socket, :upload_error, error_to_string(error))
            end)
        end
    end
    |> then(fn socket -> {:noreply, socket} end)
  end

  @doc "Converts upload error atoms to user-friendly error messages."
  @spec error_to_string(atom()) :: String.t()
  def error_to_string(:too_large), do: gettext("The file is over 100 MB.")
  def error_to_string(:not_accepted), do: gettext("Select a .zip file.")
  def error_to_string(:external_client_failure), do: gettext("The file could not be sent.")
end
