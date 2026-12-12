defmodule PremiereEcoute.Agenda.Sale.Phase do
  @moduledoc """
  One step of an on-sale campaign: a presale, the general sale, etc.

  `status` is stored (`announced`, `scheduled`, `cancelled`); `open` and `closed` are derived from the clock.
  """

  use Ecto.Schema

  import Ecto.Changeset

  @platforms %{
    "ticketmaster" => "Ticketmaster",
    "fnacspectacles" => "Fnac Spectacles",
    "seetickets" => "See Tickets",
    "dice" => "DICE",
    "axs" => "AXS",
    "eventbrite" => "Eventbrite",
    "digitick" => "Digitick",
    "shotgun" => "Shotgun",
    "livenation" => "Live Nation"
  }

  @kinds [:general, :presale, :fan_club, :venue_members, :partner]

  @type t :: %__MODULE__{
          kind: atom() | nil,
          label: String.t() | nil,
          status: :announced | :scheduled | :cancelled | nil,
          opens_at: DateTime.t() | nil,
          closes_at: DateTime.t() | nil,
          url: String.t() | nil,
          platform: String.t() | nil,
          notes: String.t() | nil,
          opens_at_local: NaiveDateTime.t() | nil,
          closes_at_local: NaiveDateTime.t() | nil
        }

  @derive {Jason.Encoder, except: [:opens_at_local, :closes_at_local]}
  @primary_key false
  embedded_schema do
    field :kind, Ecto.Enum, values: @kinds
    field :label, :string
    field :status, Ecto.Enum, values: [:announced, :scheduled, :cancelled]
    field :opens_at, :utc_datetime
    field :closes_at, :utc_datetime
    field :url, :string
    field :platform, :string
    field :notes, :string

    # Wall-clock times as typed in a form, in the sale's zone. Converted to opens_at/closes_at, never stored.
    field :opens_at_local, :naive_datetime, virtual: true
    field :closes_at_local, :naive_datetime, virtual: true
  end

  @doc """
  Phase changeset. When `opens_at_local` or `closes_at_local` are given, they are wall-clock times in `timezone`
  and set `opens_at` and `closes_at`.
  """
  @spec changeset(t(), map(), String.t() | nil) :: Ecto.Changeset.t()
  def changeset(phase, attrs, timezone \\ nil) do
    phase
    |> cast(attrs, [:kind, :label, :status, :opens_at, :closes_at, :url, :notes, :opens_at_local, :closes_at_local])
    |> put_utc(:opens_at_local, :opens_at, timezone)
    |> put_utc(:closes_at_local, :closes_at, timezone)
    |> validate_required([:kind, :url])
    |> validate_format(:url, ~r{^https?://[^\s/]+}i, message: "must be an http(s) link")
    |> validate_closes_after_opens()
    |> put_status()
    |> put_platform()
  end

  defp put_status(changeset) do
    case {get_field(changeset, :status), get_field(changeset, :opens_at)} do
      {:cancelled, _} -> changeset
      {_, nil} -> put_change(changeset, :status, :announced)
      {_, _} -> put_change(changeset, :status, :scheduled)
    end
  end

  defp put_platform(%Ecto.Changeset{valid?: true} = changeset) do
    put_change(changeset, :platform, platform(get_field(changeset, :url)))
  end

  defp put_platform(changeset), do: changeset

  @doc """
  Names the ticketing platform of a url from its domain, falling back to the host itself.

  `www.ticketmaster.fr` and `ticketmaster.com` both give "Ticketmaster".
  """
  @spec platform(String.t()) :: String.t()
  def platform(url) do
    host = url |> URI.parse() |> Map.get(:host, "") |> String.downcase() |> String.replace_prefix("www.", "")
    labels = String.split(host, ".")

    Enum.find_value(labels, host, &Map.get(@platforms, &1))
  end

  # The local fields are only an input: once converted, they leave the changes so a form shows what was typed.
  defp put_utc(changeset, local, utc, timezone) do
    if Map.has_key?(changeset.params, Atom.to_string(local)) and is_binary(timezone) do
      changeset
      |> put_change(utc, to_utc(get_change(changeset, local), timezone))
      |> delete_change(local)
    else
      changeset
    end
  end

  defp to_utc(nil, _timezone), do: nil

  defp to_utc(naive, timezone) do
    case Timex.to_datetime(naive, timezone) do
      %DateTime{} = datetime ->
        datetime |> DateTime.shift_zone!("Etc/UTC", Tzdata.TimeZoneDatabase) |> DateTime.truncate(:second)

      %Timex.AmbiguousDateTime{before: datetime} ->
        datetime |> DateTime.shift_zone!("Etc/UTC", Tzdata.TimeZoneDatabase) |> DateTime.truncate(:second)

      _ ->
        nil
    end
  end

  defp validate_closes_after_opens(changeset) do
    opens_at = get_field(changeset, :opens_at)
    closes_at = get_field(changeset, :closes_at)

    if opens_at && closes_at && DateTime.compare(closes_at, opens_at) != :gt do
      field = if Map.has_key?(changeset.params, "closes_at_local"), do: :closes_at_local, else: :closes_at
      add_error(changeset, field, "must be after the opening")
    else
      changeset
    end
  end
end
