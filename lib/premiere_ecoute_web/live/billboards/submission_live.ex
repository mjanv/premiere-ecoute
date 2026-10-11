defmodule PremiereEcouteWeb.Billboards.SubmissionLive do
  @moduledoc """
  Public LiveView for submitting playlists to active billboards.

  Accessible to non-authenticated users when billboard is active.
  """

  use PremiereEcouteWeb, :live_view

  alias PremiereEcoute.Apis.RateLimit.RateLimiter
  alias PremiereEcoute.Billboards
  alias PremiereEcoute.Billboards.Billboard

  @delete_window_ms :timer.minutes(1)
  @delete_max_per_socket 5
  @delete_max_per_billboard 30

  @impl true
  def mount(%{"id" => billboard_id}, _session, socket) do
    case Billboards.get_billboard(billboard_id) do
      nil ->
        socket
        |> put_flash(:error, gettext("Billboard not found"))
        |> redirect(to: ~p"/")
        |> then(fn socket -> {:ok, socket} end)

      %Billboard{status: :created} = _billboard ->
        socket
        |> put_flash(:error, gettext("This billboard is not yet active"))
        |> redirect(to: ~p"/")
        |> then(fn socket -> {:ok, socket} end)

      %Billboard{status: :stopped} = billboard ->
        socket
        |> assign(:billboard, billboard)
        |> assign(:url, "")
        |> assign(:pseudo, "")
        |> assign(:error_message, nil)
        |> assign(:success_message, nil)
        |> assign(:deletion_token, "")
        |> assign(:deletion_error, nil)
        |> assign(:deletion_success, nil)
        |> assign(:generated_token, nil)
        |> assign(:billboard_stopped, true)
        |> then(fn socket -> {:ok, socket} end)

      %Billboard{} = billboard ->
        socket
        |> assign(:billboard, billboard)
        |> assign(:url, "")
        |> assign(:pseudo, "")
        |> assign(:error_message, nil)
        |> assign(:success_message, nil)
        |> assign(:deletion_token, "")
        |> assign(:deletion_error, nil)
        |> assign(:deletion_success, nil)
        |> assign(:generated_token, nil)
        |> assign(:billboard_stopped, false)
        |> then(fn socket -> {:ok, socket} end)
    end
  end

  @impl true
  def handle_event("validate", params, socket) do
    {:noreply, assign(socket, url: Map.get(params, "url", ""), pseudo: Map.get(params, "pseudo", ""), error_message: nil)}
  end

  @impl true
  def handle_event("validate_deletion", params, socket) do
    {:noreply, assign(socket, deletion_token: Map.get(params, "deletion_token", ""), deletion_error: nil)}
  end

  @impl true
  def handle_event("submit", params, socket) do
    url = Map.get(params, "url", "")
    pseudo = Map.get(params, "pseudo", "")
    billboard = Billboards.get_billboard(socket.assigns.billboard.billboard_id)

    case validate_url(url) do
      {:ok, clean_url} ->
        case Billboards.add_submission(billboard, clean_url, pseudo) do
          {:ok, _updated_billboard, deletion_token} ->
            socket
            |> assign(:url, "")
            |> assign(:pseudo, "")
            |> assign(:success_message, gettext("Playlist submitted successfully!"))
            |> assign(:error_message, nil)
            |> assign(:generated_token, deletion_token)
            |> then(fn socket -> {:noreply, socket} end)

          {:error, :url_already_exists} ->
            {:noreply, assign(socket, error_message: gettext("This playlist has already been submitted"))}

          {:error, :billboard_not_active} ->
            {:noreply, assign(socket, error_message: gettext("This billboard is no longer accepting submissions"))}

          {:error, _} ->
            {:noreply, assign(socket, error_message: gettext("Failed to submit playlist. Please try again."))}
        end

      {:error, message} ->
        {:noreply, assign(socket, error_message: message)}
    end
  end

  @impl true
  def handle_event("delete_submission", params, socket) do
    deletion_token = Map.get(params, "deletion_token", "")
    billboard = socket.assigns.billboard

    with :allow <- delete_rate_limit(socket),
         true <- is_binary(deletion_token) do
      delete_submission(socket, billboard, deletion_token)
    else
      :deny ->
        {:noreply, assign(socket, deletion_error: gettext("Too many attempts. Please wait a minute and try again."))}

      false ->
        {:noreply, assign(socket, deletion_error: gettext("Invalid deletion code. Please check your code and try again."))}
    end
  end

  # Deletion codes are bearer secrets: limit guesses per connection and per billboard.
  # Fail open if the limiter is unavailable.
  defp delete_rate_limit(socket) do
    billboard_id = socket.assigns.billboard.id

    with {:allow, _} <- RateLimiter.hit("billboard_delete:socket:#{socket.id}", @delete_window_ms, @delete_max_per_socket),
         {:allow, _} <-
           RateLimiter.hit("billboard_delete:billboard:#{billboard_id}", @delete_window_ms, @delete_max_per_billboard) do
      :allow
    else
      {:deny, _} -> :deny
    end
  rescue
    _ -> :allow
  catch
    :exit, _ -> :allow
  end

  defp delete_submission(socket, billboard, deletion_token) do
    case Billboards.remove_submission_by_token(billboard, deletion_token) do
      {:ok, updated_billboard} ->
        socket
        |> assign(:billboard, updated_billboard)
        |> assign(:deletion_token, "")
        |> assign(:deletion_success, gettext("Playlist successfully removed!"))
        |> assign(:deletion_error, nil)
        |> then(fn socket -> {:noreply, socket} end)

      {:error, :token_not_found} ->
        {:noreply, assign(socket, deletion_error: gettext("Invalid deletion code. Please check your code and try again."))}

      {:error, _} ->
        {:noreply, assign(socket, deletion_error: gettext("Failed to delete playlist. Please try again."))}
    end
  end

  defp validate_url(url) do
    cond do
      String.match?(url, ~r/https:\/\/open\.spotify\.com\/playlist\/[a-zA-Z0-9]+/) ->
        {:ok, url}

      String.match?(url, ~r/https:\/\/www\.deezer\.com\/[a-z]+\/playlist\/[0-9]+/) ->
        {:ok, url}

      true ->
        {:error, gettext("Please use a valid playlist URL from Spotify or Deezer")}
    end
  end
end
