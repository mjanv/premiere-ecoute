defmodule PremiereEcoute.Podcasts.MassAssignmentTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Podcasts
  alias PremiereEcoute.Podcasts.Episode
  alias PremiereEcoute.Podcasts.Show

  setup do
    user = user_fixture()
    other = user_fixture()
    show = show_fixture(user)
    other_show = show_fixture(other)
    episode = episode_fixture(show)
    {:ok, user: user, other: other, show: show, other_show: other_show, episode: episode}
  end

  describe "update_episode/2 with crafted params" do
    test "ignores ownership, storage and status fields", %{episode: episode, other_show: other_show} do
      crafted = %{
        "title" => "New title",
        "guid" => "hijacked",
        "audio_key" => "podcasts/999/episodes/victim.mp3",
        "show_id" => other_show.id,
        "status" => "failed",
        "published_at" => nil,
        "audio_byte_size" => 1
      }

      assert {:ok, updated} = Podcasts.update_episode(episode, crafted)

      assert updated.title == "New title"
      assert updated.guid == episode.guid
      assert updated.audio_key == episode.audio_key
      assert updated.show_id == episode.show_id
      assert updated.status == episode.status
      assert updated.published_at == episode.published_at
      assert updated.audio_byte_size == episode.audio_byte_size
    end

    test "still updates user-facing metadata", %{episode: episode} do
      assert {:ok, updated} =
               Podcasts.update_episode(episode, %{"description" => "d", "season" => "2", "episode_number" => "3"})

      assert {updated.description, updated.season, updated.episode_number} == {"d", 2, 3}
    end
  end

  describe "update_show/2 with crafted params" do
    test "ignores owner and cover key", %{show: show, other: other} do
      crafted = %{"title" => "Renamed", "user_id" => other.id, "cover_key" => "podcasts/999/cover.png"}

      assert {:ok, updated} = Podcasts.update_show(show, crafted)

      assert updated.title == "Renamed"
      assert updated.user_id == show.user_id
      assert updated.cover_key == show.cover_key
    end
  end

  describe "internal changesets" do
    test "Episode.changeset/2 keeps guid, audio_key and show_id immutable once persisted", %{
      episode: episode,
      other_show: other_show
    } do
      changeset =
        Episode.changeset(episode, %{
          guid: "x",
          audio_key: "y",
          show_id: other_show.id,
          status: :processing
        })

      refute Map.has_key?(changeset.changes, :guid)
      refute Map.has_key?(changeset.changes, :audio_key)
      refute Map.has_key?(changeset.changes, :show_id)
      assert changeset.changes.status == :processing
    end

    test "Show.changeset/2 keeps user_id immutable once persisted", %{show: show, other: other} do
      changeset = Show.changeset(show, %{user_id: other.id, cover_key: "new.png"})

      refute Map.has_key?(changeset.changes, :user_id)
      assert changeset.changes.cover_key == "new.png"
    end
  end
end
