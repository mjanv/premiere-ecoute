defmodule PremiereEcouteWeb.Mcp.Components.BoundedResultsTest do
  # The server answers one request at a time: a huge one stalls every other client.
  use PremiereEcoute.DataCase, async: false

  import PremiereEcoute.AccountsFixtures

  alias Hermes.Server.Frame
  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcoute.Radio.RadioTrack
  alias PremiereEcoute.Repo
  alias PremiereEcoute.Wantlists
  alias PremiereEcouteWeb.Mcp.Components.Discography.Search.Artist, as: ArtistSearch
  alias PremiereEcouteWeb.Mcp.Components.Radio.GetTracks
  alias PremiereEcouteWeb.Mcp.Components.Radio.SaveTracks

  setup_mock(Wantlists)

  defp radio_with(count) do
    {:ok, broadcaster} =
      User.edit_user_profile(user_fixture(%{role: :streamer}), %{radio_settings: %{visibility: :public, enabled: true}})

    # Inserted directly: Radio.insert_track/3 would look each track up on the other providers.
    for i <- 1..count do
      Repo.insert!(
        RadioTrack.changeset(%RadioTrack{}, %{
          user_id: broadcaster.id,
          name: "Track #{i}",
          artist: "Artist",
          album: "Album",
          duration_ms: 1000,
          started_at: DateTime.add(DateTime.utc_now(:second), -i, :second),
          provider_ids: %{spotify: "track#{i}"}
        })
      )
    end

    broadcaster
  end

  defp text({:reply, response, _frame}), do: hd(response.content)["text"]

  test "search returns at most 50 results" do
    for i <- 1..55, do: {:ok, _} = Artist.create_if_not_exists(%{name: "Bounded #{i}"})

    assert %{"artists" => artists} = Jason.decode!(text(ArtistSearch.execute(%{name: "Bounded"}, %Frame{})))
    assert length(artists) == 50
  end

  test "radio history returns at most 200 tracks and says so" do
    broadcaster = radio_with(201)
    date_from = Date.utc_today() |> Date.add(-1) |> Date.to_iso8601()
    params = %{username: broadcaster.username, date_from: date_from, date_to: Date.to_iso8601(Date.utc_today())}

    assert %{"tracks" => tracks, "truncated" => true} = Jason.decode!(text(GetTracks.execute(params, %Frame{})))
    assert length(tracks) == 200
  end

  test "saving from a radio stops at 20 tracks and says so" do
    broadcaster = radio_with(21)
    frame = Frame.assign(%Frame{}, :current_user, user_fixture())
    expect(Wantlists.Mock, :add_radio_track, 20, fn _user_id, _spotify_id -> {:ok, %Wantlists.WantlistItem{id: 1}} end)

    message = text(SaveTracks.execute(%{username: broadcaster.username}, frame))

    assert message =~ "Saved 20 track(s)"
    assert message =~ "1 more matched"
  end
end
