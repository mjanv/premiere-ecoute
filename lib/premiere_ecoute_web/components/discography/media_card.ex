defmodule PremiereEcouteWeb.Components.MediaCard do
  @moduledoc """
  Square image grid card with hover zoom, optional badge, and text below.

  Used for albums, artists, singles, and playlists in grid listings.
  """

  use Phoenix.Component

  alias PremiereEcouteWeb.Components.Images

  import PremiereEcouteWeb.Components.PixelCard, only: [pixel_picture: 1]

  @doc """
  Renders a square image card for grid listings.

  ## Examples

      <.media_card
        src={album.cover_url}
        alt={album.name}
        title={album.name}
        subtitle={album.artist}
        navigate={~p"/discography/albums/\#{album.slug}"}
      />

      <.media_card
        src={artist_image_url}
        alt={artist.name}
        title={artist.name}
        shape="circle"
        navigate={~p"/discography/artists/\#{artist.slug}"}
      >
        <:badge>3</:badge>
      </.media_card>
  """
  attr :src, :string, default: nil, doc: "Cover image URL"
  attr :alt, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :navigate, :string, default: nil, doc: "Route for .link navigate"
  attr :href, :string, default: nil, doc: "External href for .link"
  attr :shape, :string, default: "square", values: ~w(square circle)

  attr :placeholder_class, :string,
    default: nil,
    doc: "Classes around the inner block, shown in place of the waves when there is no src"

  attr :wall, :boolean,
    default: false,
    doc: "for a grid without gaps: only the image and its badge, the text comes over it on hover"

  attr :class, :string, default: nil
  attr :rest, :global

  slot :badge, doc: "Small overlay badge shown bottom-right on the image"
  slot :inner_block, doc: "in place of the waves, with a `placeholder_class`"
  slot :caption, doc: "a third line"
  slot :overlay, doc: "Full overlay content shown on hover (replaces default zoom)"

  @spec media_card(map()) :: Phoenix.LiveView.Rendered.t()
  def media_card(assigns) do
    ~H"""
    <.link
      navigate={@navigate}
      href={@href}
      class={["group block", @class]}
      {@rest}
    >
      <div class={[
        "relative aspect-square overflow-hidden",
        !@wall && "mb-2.5",
        if(@shape == "circle", do: "rounded-full", else: "rounded-lg")
      ]}>
        <%= if @src do %>
          <img
            src={Images.proxy_url(@src)}
            alt={@alt}
            class="w-full h-full object-cover transition-transform duration-300 group-hover:scale-105"
            loading="lazy"
          />
        <% else %>
          <div
            :if={@placeholder_class}
            class={["w-full h-full flex items-center justify-center", @placeholder_class]}
          >
            {render_slot(@inner_block)}
          </div>
          <div :if={!@placeholder_class} class="board-waves pixel-amber h-full">
            <.pixel_picture id={"waves-#{:erlang.phash2({@navigate, @href, @title})}"} dot={4} />
          </div>
        <% end %>

        <%= if @badge != [] do %>
          <div class={[
            "absolute px-2.5 py-1 bg-[var(--pixel-night)] text-white text-sm font-bold flex items-center gap-1.5",
            if(@wall, do: "top-0 right-0", else: "bottom-0 left-0")
          ]}>
            {render_slot(@badge)}
          </div>
        <% end %>

        <%= if @overlay != [] do %>
          <div class="absolute inset-0 opacity-0 group-hover:opacity-100 transition-opacity duration-200">
            {render_slot(@overlay)}
          </div>
        <% end %>

        <div
          :if={@wall}
          class="absolute inset-x-0 bottom-0 px-3 py-2 bg-[var(--pixel-night)] opacity-0 group-hover:opacity-100 group-focus-visible:opacity-100 transition-opacity duration-200"
        >
          <.text title={@title} subtitle={@subtitle} caption={@caption} />
        </div>
      </div>

      <.text :if={!@wall} title={@title} subtitle={@subtitle} caption={@caption} />
    </.link>
    """
  end

  defp text(assigns) do
    ~H"""
    <p class="text-base font-extrabold truncate group-hover:text-primary transition-colors">{@title}</p>
    <p :if={@subtitle} class="text-sm board-soft truncate">{@subtitle}</p>
    <p :if={@caption != []} class="text-sm board-soft truncate">{render_slot(@caption)}</p>
    """
  end
end
