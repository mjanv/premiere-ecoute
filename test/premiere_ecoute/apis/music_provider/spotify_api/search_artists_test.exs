defmodule PremiereEcoute.Apis.MusicProvider.SpotifyApi.SearchArtistsTest do
  use PremiereEcoute.DataCase

  alias PremiereEcoute.ApiMock
  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Artist
  alias PremiereEcouteCore.Cache

  setup {Req.Test, :set_req_test_to_shared}
  setup {Req.Test, :verify_on_exit!}

  setup_all do
    token = UUID.uuid4()
    Cache.put(:tokens, :spotify, token)
    {:ok, %{token: token}}
  end

  test "search_artists/1 returns several artists, with their pictures", %{token: token} do
    ApiMock.expect(
      SpotifyApi,
      path: {:get, "/v1/search"},
      headers: [
        {"authorization", "Bearer #{token}"},
        {"content-type", "application/json"}
      ],
      params: %{"q" => "billie", "type" => "artist", "limit" => "5"},
      response: "spotify_api/search/search_for_item/artist.json",
      status: 200
    )

    assert {:ok, [%Artist{name: name, provider_ids: %{spotify: "5OlAhdgR13gu6r0MZU8eKj"}} | _]} =
             SpotifyApi.search_artists("billie")

    assert is_binary(name)
  end
end
