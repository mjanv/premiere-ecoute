defmodule PremiereEcoute.Sessions.BacklogTest do
  @moduledoc false

  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Apis.MusicProvider.SpotifyApi
  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.Backlog
  alias PremiereEcoute.Sessions.ListeningSession
  alias PremiereEcoute.Sessions.ListeningSession.Commands.PrepareListeningSession

  setup do
    {:ok, user: user_fixture(%{role: :streamer})}
  end

  defp released(overrides \\ %{}) do
    Map.merge(%{album_id: "album-#{System.unique_integer([:positive])}", name: "Discovery", artist: "Daft Punk"}, overrides)
  end

  # A session of the album of an entry, at the given status
  defp session(user, album_id, status) do
    {:ok, album} = Album.create(album_fixture(%{provider_ids: %{spotify: album_id}}))
    session = session_fixture(%{user_id: user.id, album_id: album.id, status: status, started_at: DateTime.utc_now(:second)})
    ListeningSession.preload(session)
  end

  defp reload(user, pick), do: user.id |> Backlog.get_entry(pick.id) |> elem(1)

  test "remove_entries/2 removes several entries, only those of the user" do
    user = user_fixture(%{role: :streamer})
    other = user_fixture(%{role: :streamer})
    {:ok, first} = Backlog.add_entry(user.id, %{artist: "Rihanna"})
    {:ok, second} = Backlog.add_entry(user.id, %{artist: "Adele"})
    {:ok, kept} = Backlog.add_entry(user.id, %{artist: "Raye"})
    {:ok, foreign} = Backlog.add_entry(other.id, %{artist: "Rihanna"})
    Backlog.subscribe(user.id)

    assert Backlog.remove_entries(user.id, [first.id, second.id, foreign.id]) == 2
    assert_received :backlog_changed
    assert [%{id: id}] = Backlog.list_for_user(user.id)
    assert id == kept.id
    assert [_foreign] = Backlog.list_for_user(other.id)
  end

  describe "an album that is not released" do
    test "is added with its title, its artist and what is known of its release", %{user: user} do
      assert {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rosalía", name: "Lux", release: "2027-Q2"})

      assert %{album_id: nil, release_date: ~D[2027-04-01], release_precision: :quarter} = pick
      assert Backlog.state(pick) == :coming
    end

    test "can be only an artist", %{user: user} do
      assert {:ok, pick} =
               Backlog.add_entry(user.id, %{artist: "Rihanna", artist_id: "5pKCCKE2ajJHZ9KAiaK11H", release: "2027"})

      assert %{name: nil, artist: "Rihanna", release_precision: :year} = pick
    end

    test "needs an artist", %{user: user} do
      assert {:error, changeset} = Backlog.add_entry(user.id, %{name: "Lux"})
      assert %{artist: ["can't be blank"]} = errors_on(changeset)
    end

    test "has no date when nothing is known", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rihanna"})

      assert Backlog.state(pick) == :no_date
    end

    test "refuses a release that is not one", %{user: user} do
      assert {:error, changeset} = Backlog.add_entry(user.id, %{artist: "Rihanna", release: "soon"})
      assert %{release: [message]} = errors_on(changeset)
      assert message =~ "2027-Q2"
    end

    test "only a day is estimated", %{user: user} do
      {:ok, day} = Backlog.add_entry(user.id, %{artist: "Rihanna", release: "2027-05-14", release_estimated: true})
      {:ok, month} = Backlog.add_entry(user.id, %{artist: "Adele", release: "2027-05", release_estimated: true})

      assert day.release_estimated
      refute month.release_estimated
    end

    test "is there once for a title, whatever its case", %{user: user} do
      {:ok, first} = Backlog.add_entry(user.id, %{artist: "Rosalía", name: "Lux"})
      {:ok, second} = Backlog.add_entry(user.id, %{artist: "ROSALÍA", name: "lux"})

      assert second.id == first.id
    end

    test "can be there twice for an artist alone", %{user: user} do
      {:ok, first} = Backlog.add_entry(user.id, %{artist: "Rihanna"})
      {:ok, second} = Backlog.add_entry(user.id, %{artist: "Rihanna"})

      assert second.id != first.id
    end
  end

  describe "update_entry/3" do
    test "changes what is given and leaves the rest", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rihanna", release: "2027"})

      assert {:ok, pick} = Backlog.update_entry(user.id, pick.id, %{name: "R9"})
      assert %{name: "R9", artist: "Rihanna", release_precision: :year} = pick

      assert {:ok, pick} = Backlog.update_entry(user.id, pick.id, %{release: "2027-05-14"})
      assert %{name: "R9", release_date: ~D[2027-05-14], release_precision: :day} = pick
    end

    test "an empty release makes it unknown again", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rihanna", release: "2027-05-14", release_estimated: true})

      assert {:ok, pick} = Backlog.update_entry(user.id, pick.id, %{release: nil})
      assert %{release_date: nil, release_precision: :unknown, release_estimated: false} = pick
    end

    test "the entry of someone else is not found", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rihanna"})

      assert Backlog.update_entry(user_fixture().id, pick.id, %{name: "R9"}) == {:error, :not_found}
    end
  end

  describe "link_album/3" do
    test "fills in the album of an entry", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, %{artist: "rihanna", release: "2027"})

      assert {:ok, linked} =
               Backlog.link_album(user.id, pick.id, %{
                 album_id: "r9",
                 name: "R9",
                 artist: "Rihanna",
                 cover_url: "https://c/r9.jpg"
               })

      assert %{album_id: "r9", name: "R9", artist: "Rihanna", cover_url: "https://c/r9.jpg"} = linked
      assert linked.id == pick.id
      assert Backlog.state(linked) == :ready
    end

    test "becomes the entry that already has this album", %{user: user} do
      {:ok, waiting} = Backlog.add_entry(user.id, %{artist: "Rihanna"})
      {:ok, existing} = Backlog.add_entry(user.id, released(%{album_id: "r9"}))

      assert {:ok, linked} = Backlog.link_album(user.id, waiting.id, released(%{album_id: "r9"}))

      assert linked.id == existing.id
      assert [%{album_id: "r9"}] = Backlog.list_for_user(user.id)
    end
  end

  describe "the session of an entry" do
    test "makes it done once it is stopped", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, released(%{album_id: "done"}))
      session = session(user, "done", :preparing)

      :ok = Backlog.link_session(session)
      assert Backlog.state(reload(user, pick)) == :ready

      {:ok, _session} = ListeningSession.update(session, %{status: :stopped})
      assert Backlog.state(reload(user, pick)) == :done
    end

    test "gives the entry back when it is deleted", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, released(%{album_id: "deleted"}))
      session = session(user, "deleted", :stopped)
      :ok = Backlog.link_session(session)

      {:ok, _session} = ListeningSession.delete(session)

      assert Backlog.state(reload(user, pick)) == :ready
    end

    test "is not linked to the entry of someone else", %{user: user} do
      other = user_fixture()
      {:ok, pick} = Backlog.add_entry(other.id, released(%{album_id: "shared"}))

      :ok = Backlog.link_session(session(user, "shared", :stopped))

      assert Backlog.state(reload(other, pick)) == :ready
    end

    test "is the one prepared with its album, wherever it was chosen", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, released(%{album_id: "prepared"}))
      album = album_fixture(%{provider_ids: %{spotify: "prepared"}})
      Hammox.expect(SpotifyApi.Mock, :get_album, fn "prepared" -> {:ok, album} end)

      command = %PrepareListeningSession{source: :album, user_id: user.id, album_id: "prepared", vote_options: ["0", "1"]}
      {:ok, session, _events} = PremiereEcoute.apply(command)

      assert reload(user, pick).session_id == session.id
    end

    test "adding a done album again opens its entry again", %{user: user} do
      {:ok, pick} = Backlog.add_entry(user.id, released(%{album_id: "again"}))
      :ok = Backlog.link_session(session(user, "again", :stopped))

      assert {:ok, again} = Backlog.add_entry(user.id, released(%{album_id: "again"}))

      assert again.id == pick.id
      assert Backlog.state(again) == :ready
    end
  end

  describe "the random draw" do
    setup %{user: user} do
      {:ok, _waiting} = Backlog.add_entry(user.id, %{artist: "Rihanna"})
      {:ok, _done} = Backlog.add_entry(user.id, released(%{album_id: "done"}))
      :ok = Backlog.link_session(session(user, "done", :stopped))
      :ok
    end

    test "draws only what can be played and was not", %{user: user} do
      assert Backlog.random_entry(user.id) == nil

      {:ok, ready} = Backlog.add_entry(user.id, released())
      assert Backlog.random_entry(user.id).id == ready.id
    end
  end

  describe "subscribe/1" do
    test "tells of every change, to its streamer only", %{user: user} do
      Backlog.subscribe(user.id)

      {:ok, pick} = Backlog.add_entry(user.id, %{artist: "Rihanna"})
      assert_receive :backlog_changed
      {:ok, _} = Backlog.update_entry(user.id, pick.id, %{name: "R9"})
      assert_receive :backlog_changed
      {:ok, _} = Backlog.link_album(user.id, pick.id, released())
      assert_receive :backlog_changed
      {:ok, _} = Backlog.remove_entry(user.id, pick.id)
      assert_receive :backlog_changed
      {:ok, suggested} = Backlog.add_viewer_entry(user.id, released(), "someone")
      assert_receive :backlog_changed
      Backlog.remove_entries(user.id, [suggested.id])
      assert_receive :backlog_changed

      {:ok, _} = Backlog.add_entry(user_fixture().id, %{artist: "Rihanna"})
      refute_receive :backlog_changed, 20
    end
  end
end
