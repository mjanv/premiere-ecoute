# 🎨 Frontend & Design System guide

## Tech stack

- [Tailwind CSS v4](https://tailwindcss.com) — utility-first CSS
- [daisyUI](https://daisyui.com/components/) — component layer on top of Tailwind
- [Phoenix Storybook](https://github.com/phenixdigital/phoenix_storybook) — component catalog at `/storybook`
- [Heroicons](https://heroicons.com) — icon set, available via `<.icon name="hero-*" />`

---

## Token system

Two layers coexist — do not mix them up.

### 1. Fixed dark palette (`assets/css/base/colors.css`)

CSS custom properties with hardcoded values. Used by **always-dark chrome**: header, drawer, panel, and any inline `style=` attribute in templates.

```css
--color-dark-900   /* deepest backgrounds */
--color-dark-800   /* elevated surfaces (cards inside dark chrome) */
--color-dark-700   /* borders, dividers */
--color-dark-300   /* body text */
--color-primary-600  /* brand purple */
--color-primary-400  /* lighter purple, links */
--gradient-primary   /* purple→pink horizontal gradient */
```

**Rule:** use these vars when the element is intentionally dark regardless of the active theme (header menus, drawers, panels).

The navigation and the pixel cards have their own palette, the `--pixel-*` variables of `components/menu.css`.

### 2. daisyUI semantic tokens

Defined by the `@plugin "../vendor/daisyui-theme"` blocks in `assets/css/app.css`. These adapt to the active theme (light/dark).

Key tokens:

| Token | Usage |
|---|---|
| `--color-base-100/200/300` | Page and card backgrounds |
| `--color-base-content` | Body text |
| `--color-primary` / `--color-primary-content` | Brand accent, CTA buttons |
| `--color-neutral` | Borders, dividers in content areas |
| `--color-error/success/warning/info` | Semantic state colors |

In Tailwind classes: `bg-base-200`, `text-base-content`, `border-neutral`, `bg-primary`, `text-error`, etc.

**Rule:** use these tokens in content-area components (`Card`, `EmptyState`, modal body, form inputs) — anything that should adapt when the theme switches.

### Semantic surface classes (`backgrounds.css`, `effects.css`)

Pre-built utility classes that bridge the two layers for common patterns:

```css
/* backgrounds */
.bg-surface           /* base-300 */
.bg-surface-elevated  /* base-200 */
.bg-surface-card      /* between base-200 and base-300 */
.bg-surface-interactive /* neutral */

/* borders */
.border-surface        /* neutral */
.border-surface-light  /* neutral/80 */

/* text */
.text-surface          /* base-content */
.text-surface-muted    /* base-content/50 */
.text-surface-bright   /* base-content */
.text-surface-primary  /* base-content */

/* hover */
.hover-surface:hover         /* neutral bg */
.hover-surface-elevated:hover /* neutral bg */
```

---

## Component auto-imports

Every LiveView and component module gets these imports for free via `html_helpers()` in `premiere_ecoute_web.ex` — no explicit `import` needed:

| Module | Functions |
|---|---|
| `CoreComponents` | `button`, `flash`, `icon`, `input`, `table`, `header`, `list`, `simple_form` + delegates below |
| `CoreComponents` (delegates) | `activity_card`, `album_display`, `track_display`, `playlist_display`, `page_header`, `status_badge`, `loading_spinner`, `skeleton_element`, `loading_overlay` |
| `Components.Images` | `cover`, `avatar` |
| `Components.Modal` | `modal`, `show_modal`, `hide_modal` |
| `Components.Backgrounds` | `gradient_bg` |
| `Components.Board` | `board_title`, `board_list`, `board_row`, `board_tag`, `board_lamps`, `board_panel`, `board_step`, `board_setting`, `board_switch`, `board_bar`, `board_choices`, `board_pager` |
| `Components.Card` | `card` |
| `Components.EmptyState` | `empty_state` |
| `Components.MediaCard` | `media_card` |
| `Components.MonthGrid` | `month_grid`, a month in square days filled by what is on them |
| `Components.PixelCard` | `pixel_card`, `pixel_caption`, `pixel_tube`, `pixel_picture`, `pixel_text`, `pixel_title`, `pixel_hero`, `lamp_ball` |
| `Components.PixelIcon` | `pixel_icon` |
| `Components.ProviderIcon` | `provider_icon` (the content security policy blocks the images of other sites) |
| `Components.StatsCard` | `stats_card` |

Components **not** auto-imported (import per-module when needed): `Search`, `Drawer`, `WikipediaDrawer`, `Navigation.Back`, `Navigation.DayNav`, `AlbumTrackDisplay` (direct).

---

## Button component

`<.button>` is auto-imported everywhere via `CoreComponents`. Use it for all interactive buttons and link-buttons.

```heex
<.button>Default (primary soft)</.button>
<.button variant="primary">Primary</.button>
<.button variant="secondary">Secondary</.button>
<.button variant="ghost">Ghost</.button>
<.button variant="outline">Outline</.button>
<.button variant="danger">Delete</.button>
<.button variant="pixel">On a pixel card or the header</.button>
<.button variant="icon" aria-label="Close"><.icon name="hero-x-mark" /></.button>

<%!-- Sizes --%>
<.button size="xs">Tiny</.button>
<.button size="sm">Small</.button>
<.button>Medium (default)</.button>
<.button size="lg">Large</.button>

<%!-- As a link --%>
<.button navigate={~p"/sessions"}>Sessions</.button>
<.button href="https://spotify.com" target="_blank">Open Spotify</.button>
```

**Rule:** never use raw `<button class="bg-... px-... py-...">` for action buttons. Always use `<.button>` with a variant. The only acceptable raw `<button>` is for highly custom interactions where the daisyUI `btn` base class would conflict (e.g. toggle switches, carousel dots).

---

## Navigation

`Components.Menu.sections/1` declares every page of the menu once. The rail, with the menus of the sections that hold several pages, the bar of a phone and its tabs are drawn from it. To add a page, add it there and pass its identifier as `current_page` to `<Layouts.app>`. A page that needs the room hides the tabs with `tabs={false}`.

---

## Media card component

`<.media_card>` is auto-imported everywhere. Use it for all square image grid items — albums, artists, singles, playlists.

```heex
<%!-- Basic album card --%>
<.media_card
  src={album.cover_url}
  alt={album.name}
  title={album.name}
  subtitle={album.artist}
  navigate={~p"/discography/albums/\#{album.slug}"}
/>

<%!-- With badge (review count) --%>
<.media_card src={album.cover_url} alt={album.name} title={album.name} navigate={...}>
  <:badge :if={@count > 0}>
    <.icon name="hero-pencil" class="w-3 h-3" />{@count}
  </:badge>
</.media_card>

<%!-- Artist (circle shape, placeholder initials) --%>
<.media_card
  src={Artist.image_url(artist, 320)}
  alt={artist.name}
  title={artist.name}
  shape="circle"
  placeholder_class="bg-purple-900/30 border border-purple-500/20"
  navigate={~p"/discography/artists/\#{artist.slug}"}
>
  <span class="text-4xl font-bold text-purple-300">
    {String.upcase(String.first(artist.name || "?"))}
  </span>
</.media_card>
```

Without a `src` nor an inner block, waves are drawn.

**Attrs:** `src`, `alt` (required), `title` (required), `subtitle`, `navigate`, `href`, `wall` (a grid without gaps, the text on hover), `shape` (`square`|`circle`), `placeholder_class`, `class`
**Slots:** `:badge` (bottom-left overlay), `:caption` (third line), `:overlay` (full hover overlay), inner block (placeholder content when no `src`)

---

## Page palette and header

`Layouts.app` puts the class `pixel-page` on every page (`assets/css/base/pixel_page.css`). It draws the dotted background in pastel violet and pink, in greys under the menu, the header and the footer, and sets the Tailwind and daisyUI colours again, so `purple-*`, `slate-*` or `bg-base-200` come out in the pixel palette, with square corners. The pages look the same in the light and dark themes. Add the class yourself on a page that does not use `Layouts.app`.

Start a page with `<.page_header>`, in the colour of its section. Put its buttons in the slot, the main one with `variant="pixel"`: they become blocks of the header. `actions="side"` makes them tall keys next to the title, for one or two short labels. A button with `aria-pressed` is a switch. Set `lamps={false}` when the title is typed by a user.

```heex
<.page_header title={gettext("Automations")} subtitle={gettext("...")} palette="amber">
  <:action><.button navigate={~p"/playlists/automations/new"} variant="pixel">New</.button></:action>
</.page_header>
```

The page of a record (album, single, artist, session) opens on `<.pixel_hero src={@album.cover_url} />`, its cover in dots of its own colours.

---

## Boards

The content of a page, under its header, is on dark boards with dotted lines. The colour is only in small things: the covers, the lamps, the square of a state.

```heex
<.board_title title={gettext("In progress")} count={6} />
<.board_list palette="rose">
  <.board_row :for={c <- @collections} id={"collection-\#{c.id}"} title={c.title} subtitle={c.owner} cover={c.cover_url} navigate={...}>
    <:fact><.status_badge status={c.status} /></:fact>
    <:fact><.board_lamps count={34} total={60} /></:fact>
    <:tool><.button variant="primary">{gettext("Resume")}</.button></:tool>
  </.board_row>
</.board_list>

<.board_panel title={gettext("Rules")}>
  <.board_setting title={gettext("Autostart")} description={gettext("...")}>
    <.board_switch checked={@autostart} label={gettext("Autostart")} phx-click="toggle_autostart" />
  </.board_setting>
  <:button><.button variant="primary">{gettext("Save")}</.button></:button>
</.board_panel>

<.board_bar>
  <.board_choices label={gettext("Period")}>
    <:choice selected={@period == :month} event="set_period" value={%{period: "month"}}>{gettext("Month")}</:choice>
  </.board_choices>
</.board_bar>
```

- The covers of the rows are in their own colours, the two inks are for the pixel cards.
- `cover={nil}` draws the `icon` of the row, a record by default, no `cover` leaves no room for one. The link of a row covers it all, except its `:tool` and its `:lead`, a box to tick before the cover.
- One main button (`variant="primary"`, cream) in a panel or a row, the others `outline` or `ghost`.
- What something is (`Album`, `Streamer`) is a `<.board_tag palette="lilac">`, a word in a box in the ink of the palette (of the list by default). Never leave it as loose text.
- A state is a `<.status_badge>`: a square and a word, `success` for what runs, `warning` for what needs the user.
- Nothing to show is an `<.empty_state title description palette>`, with what to do about it in `:action`.
- A form step by step is made of `<.board_step number title>`, in a container with the hook `AriadneThread`. Its large choices are buttons with the class `board-option` and `aria-pressed`.
- What drops over the page is a `board-drop`, with `board-drop-menu` for a menu and `board-drop-item` on its entries.
- For another layout, the classes `board`, `board-panel`, `board-title`, `board-lines` and `board-label` of `components/board.css` work on their own.

---

## Pixel cards

Posters with a title in lamps and a picture in two inks, used on the home page. The colours come from a palette (`plum`, `lilac`, `mint`, `moss`, `amber`, `rose`, `sand`, `sky`, `leaf`, `coral`), declared in `components/pixel_card.css`.

```heex
<.pixel_card id="soon" title={gettext("Soon")} palette="mint" src={album.cover_url}>
  <.pixel_caption title={album.name} subtitle={album.artist} navigate={~p"/discography/albums/\#{album.slug}"} />
</.pixel_card>

<.pixel_tube id="last-1" title={album.name} palette="sky" src={album.cover_url} score="8" href={...} />
```

They fill the height their container gives them. Keep titles short: the lamps shrink to fit a long one.

---

## Modal component

The `<.modal>` component (`lib/premiere_ecoute_web/components/cards/modal.ex`) has two variants.

### JS-state (no server round-trip)

Show/hide without touching LiveView assigns. Use for purely presentational dialogs.

```heex
<%!-- Trigger --%>
<.button phx-click={show_modal("my-modal")}>Open</.button>

<%!-- Modal (always in DOM, hidden by default) --%>
<.modal id="my-modal">
  <:header>Title</:header>
  <p>Content</p>
  <:footer>
    <.button phx-click={hide_modal("my-modal")}>Close</.button>
  </:footer>
</.modal>
```

### Server-state (controlled by assign)

Use when the modal content depends on server data (selected record, form state, etc.).

```heex
<%= if @show_modal do %>
  <.modal id="detail-modal" show on_cancel="close_modal">
    <:header>Record Details</:header>
    <p>{@selected_record.name}</p>
    <:footer>
      <.button phx-click="close_modal">Close</.button>
      <.button phx-click="save" class="btn-primary">Save</.button>
    </:footer>
  </.modal>
<% end %>
```

**Attrs:**

| Attr | Type | Default | Description |
|---|---|---|---|
| `id` | string | required | Used for DOM targeting |
| `show` | boolean | `false` | Server-state: render as visible |
| `on_cancel` | JS or string | auto | JS command or event name to fire on close |
| `size` | string | `"md"` | `sm md lg xl xxl full` |
| `class` | string | — | Extra classes on the content box |

**Slots:** `:header`, `:inner_block` (required), `:footer`

**Rule:** never write a raw `<div class="fixed inset-0 ... z-50">` modal shell. Always use `<.modal>`.

---

## Development workflow

### Adding a new component

1. Create the module in the appropriate subdirectory under `lib/premiere_ecoute_web/components/`
2. If it should be universally available, add an `import` in `html_helpers()` in `premiere_ecoute_web.ex` and an entry in the `Boundary` exports list
3. Add a `.story.exs` file under `storybook/` to document it
4. Use daisyUI semantic tokens in the component — not the fixed dark palette vars

### Storybook

Visit [http://localhost:4000/storybook](http://localhost:4000/storybook) during development to browse and test components in isolation. Stories live in `storybook/`.

### CSS files

```
assets/css/
├── app.css                    # Entry point: imports, daisyUI plugin + themes
├── base/
│   ├── colors.css             # Fixed dark palette vars + gradient definitions
│   └── typography.css         # Font stack, weight utilities
└── components/
    ├── board.css             # Boards: panels, rows, states, filters
    ├── backlog.css           # Month of the planning, covers to choose from
    ├── backgrounds.css        # .bg-surface-* utilities + gradient classes
    ├── buttons.css            # .btn-primary / .btn-secondary overrides
    ├── effects.css            # .border-surface-*, .text-surface-*, .hover-surface-*
    ├── pixel_card.css         # Pixel cards and their palettes
    └── menu.css               # Navigation rail and phone bar, section tabs, header
```
