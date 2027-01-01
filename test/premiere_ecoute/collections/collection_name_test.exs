defmodule PremiereEcoute.Collections.CollectionNameTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Accounts.Scope
  alias PremiereEcoute.Collections.CollectionSession
  alias PremiereEcoute.Collections.CollectionSession.Commands.PrepareCollectionSession
  alias PremiereEcouteCore.CommandBus

  defp prepare(name) do
    user = user_fixture(%{twitch: %{user_id: "1234"}})

    CommandBus.apply(%PrepareCollectionSession{
      scope: Scope.for_user(user),
      name: name,
      origin_playlist_id: collection_library_playlist_fixture(user).id,
      destination_playlist_id: collection_library_playlist_fixture(user).id
    })
  end

  describe "name" do
    test "is saved without surrounding spaces" do
      {:ok, session, _events} = prepare("  Summer cleanup  ")

      assert CollectionSession.get(session.id).name == "Summer cleanup"
    end

    test "is optional, a blank one is not saved" do
      {:ok, session, _events} = prepare("   ")

      assert session.name == nil
    end

    test "is at most 100 characters" do
      {:error, changeset} = prepare(String.duplicate("a", 101))

      assert "should be at most 100 character(s)" in errors_on(changeset).name
    end
  end

  describe "title/1" do
    test "is the name of the collection" do
      user = user_fixture()
      session = collection_session_fixture(user, %{name: "Summer cleanup"})

      assert CollectionSession.title(session) == "Summer cleanup"
    end

    test "is the title of the origin playlist without a name" do
      user = user_fixture()

      assert CollectionSession.title(collection_session_fixture(user)) == "Origin Playlist"
    end
  end
end
