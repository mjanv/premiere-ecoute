defmodule PremiereEcouteWeb.Components.PixelCard do
  @moduledoc """
  Cards in the look of a pixel poster: a title in lamps, a picture in two inks and a caption.

  The drawings are canvases filled by the PixelCanvas hook. A palette, set on the card, gives them their colours.
  """

  use Phoenix.Component
  use Gettext, backend: PremiereEcoute.Gettext

  import PremiereEcouteWeb.Components.Images, only: [proxy_url: 1]

  @palettes ~w(plum lilac mint moss amber rose sand sky leaf coral)

  @doc """
  Renders a card: its title in lamps, its picture and, in the inner block, what goes under it.

  The title is in capitals without accents. Its lamps get smaller when it is too long for the card.

  ## Examples

      <.pixel_card id="soon" title={gettext("Soon")} palette="mint" src={album.cover_url}>
        <.pixel_caption title={album.name} subtitle={album.artist} navigate={~p"/discography"} />
      </.pixel_card>

      <.pixel_card id="year" title="2026" palette="lilac">
        <:picture><.lamp_ball id="year-ball" count={108} /></:picture>
        ...
      </.pixel_card>
  """
  @spec pixel_card(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :palette, :string, required: true, values: @palettes
  attr :src, :string, default: nil, doc: "URL of the picture, waves are drawn without it"
  attr :size, :string, default: "md", values: ~w(md lg), doc: "size of the title, and of the dots of the picture"
  attr :class, :any, default: nil
  attr :rest, :global
  slot :picture, doc: "replaces the picture"
  slot :inner_block

  def pixel_card(assigns) do
    ~H"""
    <article id={@id} class={["pixel-card", "pixel-#{@palette}", @class]} aria-labelledby={"#{@id}-heading"} {@rest}>
      <h2 class={["pixel-title", @size == "lg" && "pixel-title-large"]}>
        <span id={"#{@id}-heading"} class="sr-only">{@title}</span>
        <.pixel_canvas id={"#{@id}-title"} draw="title" text={@title} cell={if @size == "lg", do: 8, else: 5} />
      </h2>
      <div class="pixel-picture">
        <%= if @picture != [] do %>
          {render_slot(@picture)}
        <% else %>
          <.pixel_picture id={"#{@id}-picture"} src={@src} dot={if @size == "lg", do: 4, else: 3} />
        <% end %>
      </div>
      {render_slot(@inner_block)}
    </article>
    """
  end

  @doc """
  Renders a title in lamps, on a board that fills the element it is in.
  """
  @spec pixel_title(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :cell, :integer, default: 5, doc: "size of a lamp, smaller when the title is too long"
  attr :board, :string, default: "title", values: ~w(title plate), doc: "lamps, or the lit holes of a plate"

  def pixel_title(assigns) do
    ~H"""
    <span class="sr-only">{@title}</span>
    <.pixel_canvas id={@id} draw={@board} text={@title} cell={@cell} />
    """
  end

  @doc """
  Renders the caption of a card: two lines, and an arrow or the actions of the card.

  With a link, the whole card opens it.
  """
  @spec pixel_caption(map()) :: Phoenix.LiveView.Rendered.t()
  attr :title, :string, required: true
  attr :subtitle, :string, default: nil
  attr :rest, :global, include: ~w(href navigate patch target rel), doc: "the link of the card, or its `phx-click`"
  slot :action, doc: "buttons, in place of the arrow"

  def pixel_caption(assigns) do
    assigns = assign(assigns, :link?, Enum.any?([:href, :navigate, :patch, :"phx-click"], &assigns.rest[&1]))

    ~H"""
    <div class="pixel-caption">
      <div class="min-w-0">
        <.link :if={@link?} class="pixel-cover-link" {@rest}><b>{@title}</b></.link>
        <b :if={!@link?}>{@title}</b>
        <span :if={@subtitle} class="pixel-soft">{@subtitle}</span>
      </div>
      {render_slot(@action)}
      <PremiereEcouteWeb.CoreComponents.icon :if={@link? and @action == []} name="hero-arrow-right" class="pixel-arrow w-5 h-5" />
    </div>
    """
  end

  @doc """
  Renders a tall and narrow card: a picture, a title that goes up and a score.

  A session without a score has a dash.
  """
  @spec pixel_tube(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :palette, :string, required: true, values: @palettes
  attr :src, :string, default: nil
  attr :score, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global, include: ~w(href navigate patch)

  def pixel_tube(assigns) do
    ~H"""
    <.link id={@id} class={["pixel-card pixel-tube", "pixel-#{@palette}", @class]} title={@title} {@rest}>
      <div class="pixel-picture">
        <.pixel_picture id={"#{@id}-picture"} src={@src} dot={3} />
      </div>
      <div class="pixel-tube-title"><b>{@title}</b></div>
      <div class="pixel-tube-score">
        <.pixel_text :if={@score} id={"#{@id}-score"} text={@score} cell={if String.length(@score) > 2, do: 4, else: 6} />
        <span :if={!@score} class="pixel-tube-none"><span class="sr-only">{gettext("No score")}</span></span>
      </div>
    </.link>
    """
  end

  @doc """
  Renders the picture of a card, in the two colours of its palette. It fills the element it is in.
  """
  @spec pixel_picture(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :src, :string, default: nil
  attr :dot, :integer, default: 3, doc: "size of its pixels"
  attr :colors, :boolean, default: false, doc: "whether it is in the few colours it is made of, not in two inks"
  attr :waves, :boolean, default: true, doc: "whether waves are drawn when there is no picture"

  def pixel_picture(assigns) do
    ~H"""
    <.pixel_canvas id={@id} draw={if @colors, do: "colors", else: "picture"} src={proxy_url(@src)} dot={@dot} waves={@waves} />
    """
  end

  @doc """
  Renders the backdrop of the page of a record: its cover, in the few colours it is made of, fading into the page.

  It goes behind the content, at the top of a parent with `relative`.
  """
  @spec pixel_hero(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, default: "page-hero"
  attr :src, :string, default: nil
  attr :palette, :string, default: "plum", values: @palettes, doc: "of the waves, when there is no cover"
  attr :short, :boolean, default: false, doc: "when the content of the page starts higher"

  def pixel_hero(assigns) do
    ~H"""
    <div class={["pixel-hero", @short && "pixel-hero-short", "pixel-#{@palette}"]} aria-hidden="true">
      <.pixel_canvas id={@id} draw="colors" src={proxy_url(@src)} dot={5} />
    </div>
    """
  end

  @doc """
  Renders a short text, such as a score, in square pixels of `cell` CSS pixels. It is seven of them high.
  """
  @spec pixel_text(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :text, :string, required: true
  attr :cell, :any, default: 6
  attr :class, :any, default: nil

  def pixel_text(assigns) do
    ~H"""
    <span class={["pixel-text", @class]}>
      <span class="sr-only">{@text}</span>
      <.pixel_canvas id={@id} draw="text" text={@text} cell={@cell} />
    </span>
    """
  end

  @doc """
  Renders a ball of lamps, `count` of which are lit. It fills the element it is in.
  """
  @spec lamp_ball(map()) :: Phoenix.LiveView.Rendered.t()
  attr :id, :string, required: true
  attr :count, :integer, required: true

  def lamp_ball(assigns) do
    ~H"""
    <.pixel_canvas id={@id} draw="ball" count={@count} />
    """
  end

  attr :id, :string, required: true
  attr :draw, :string, required: true
  attr :text, :string, default: nil
  attr :cell, :any, default: nil
  attr :src, :string, default: nil
  attr :dot, :integer, default: 3
  attr :count, :integer, default: nil
  attr :waves, :boolean, default: true

  # The hook sizes the canvas. LiveView leaves it alone but for its data attributes
  defp pixel_canvas(assigns) do
    ~H"""
    <canvas
      id={@id}
      phx-hook="PixelCanvas"
      phx-update="ignore"
      aria-hidden="true"
      data-draw={@draw}
      data-text={@text}
      data-cell={@cell}
      data-src={@src}
      data-dot={@dot}
      data-count={@count}
      data-waves={to_string(@waves)}
    ></canvas>
    """
  end
end
