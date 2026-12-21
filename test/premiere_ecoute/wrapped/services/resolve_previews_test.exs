defmodule PremiereEcoute.Wrapped.Services.ResolvePreviewsTest do
  # Not async: sound is toggled in the application environment
  use PremiereEcoute.DataCase, async: false

  alias PremiereEcoute.Apis.MusicProvider.DeezerApi.Mock, as: DeezerApi
  alias PremiereEcoute.Wrapped
  alias PremiereEcoute.Wrapped.Appearance
  alias PremiereEcoute.Wrapped.Card
  alias PremiereEcoute.Wrapped.Services.ResolvePreviews

  defp card(names) when is_list(names),
    do: %{"type" => "next_tracks", "previews" => Enum.map(names, &%{"artist" => "Artist", "name" => &1})}

  defp card(name), do: card([name])

  defp sound(enabled?) do
    config = Application.get_env(:premiere_ecoute, Wrapped, [])
    Application.put_env(:premiere_ecoute, Wrapped, Keyword.put(config, :sound, enabled?))
    on_exit(fn -> Application.put_env(:premiere_ecoute, Wrapped, config) end)
  end

  # Tells the test about every lookup: an unexpected call would otherwise be rescued and go unnoticed
  defp deezer(answer) do
    test = self()

    stub(DeezerApi, :get_track_preview, fn artist, name ->
      send(test, {:lookup, artist, name})
      answer.(name)
    end)
  end

  describe "previews/1, sound disabled" do
    test "resolves nothing and looks nothing up" do
      sound(false)
      deezer(fn _ -> {:ok, "https://preview"} end)

      assert ResolvePreviews.previews([card("One"), %{"previews" => []}]) == [[], []]
      refute_received {:lookup, _, _}
    end
  end

  describe "previews/1, sound enabled" do
    setup do
      sound(true)
    end

    test "resolves the URLs of each card, in card order" do
      deezer(fn name -> {:ok, "https://preview/#{name}"} end)

      assert ResolvePreviews.previews([card("One"), card("Two"), card("Three")]) ==
               [["https://preview/One"], ["https://preview/Two"], ["https://preview/Three"]]

      assert_received {:lookup, "Artist", "One"}
    end

    test "keeps the tracks of a card in their order, and leaves out those without preview" do
      deezer(fn
        "Unknown" -> {:ok, nil}
        name -> {:ok, "https://preview/#{name}"}
      end)

      assert ResolvePreviews.previews([card(~w(One Unknown Two)), card("Three"), card(~w(Four Five))]) == [
               ["https://preview/One", "https://preview/Two"],
               ["https://preview/Three"],
               ["https://preview/Four", "https://preview/Five"]
             ]
    end

    test "looks nothing up for a card without track" do
      deezer(fn _ -> {:ok, "https://preview"} end)

      cards = [%{"type" => "cover_wall", "previews" => []}, %{"type" => "cover_wall"}, card("One")]

      assert ResolvePreviews.previews(cards) == [[], [], ["https://preview"]]
      assert_received {:lookup, "Artist", "One"}
      refute_received {:lookup, _, _}
    end

    # Cards are read as stored (string keys): a %Card{} struct fresh from a card module has no previews here
    test "reads stored cards only" do
      deezer(fn _ -> {:ok, "https://preview"} end)
      card = %Card{type: :top_album, appearance: %Appearance{}, previews: [%Card.Track{artist: "Artist", name: "One"}]}

      assert ResolvePreviews.previews([card]) == [[]]
      assert ResolvePreviews.previews([card |> Jason.encode!() |> Jason.decode!()]) == [["https://preview"]]
    end

    test "gives no URL when Deezer has no preview or fails" do
      deezer(fn
        "Unknown" -> {:ok, nil}
        "Broken" -> {:error, :quota}
        _ -> {:ok, "https://preview"}
      end)

      assert ResolvePreviews.previews([card("Unknown"), card("Broken"), card("One")]) == [[], [], ["https://preview"]]
    end

    test "survives a lookup that raises or exits" do
      deezer(fn
        "Raise" -> raise "boom"
        "Exit" -> exit(:boom)
        _ -> {:ok, "https://preview"}
      end)

      assert ResolvePreviews.previews([card("Raise"), card("One"), card("Exit")]) == [[], ["https://preview"], []]
    end

    test "resolves nothing without card" do
      assert ResolvePreviews.previews([]) == []
    end
  end
end
