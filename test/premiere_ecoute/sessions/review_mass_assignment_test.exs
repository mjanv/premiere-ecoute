defmodule PremiereEcoute.Sessions.ReviewMassAssignmentTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Discography.Album
  alias PremiereEcoute.Sessions.ListeningSession.Review
  alias PremiereEcoute.Sessions.Reviews

  setup do
    streamer = user_fixture()
    viewer = user_fixture()
    victim = user_fixture()

    {:ok, album} = Album.create(album_fixture(%{provider_ids: %{spotify: "album-mass"}, name: "M"}))
    session = session_fixture(%{user_id: streamer.id, status: :stopped, album_id: album.id})
    other_session = session_fixture(%{user_id: streamer.id, status: :stopped, album_id: album.id})

    {:ok, streamer: streamer, viewer: viewer, victim: victim, session: session, other_session: other_session, album: album}
  end

  describe "Review.changeset/2" do
    test "ignores role, user_id, session_id and album_id" do
      changeset =
        Review.changeset(%Review{}, %{"role" => "streamer", "user_id" => 1, "session_id" => 2, "album_id" => 3, "content" => "ok"})

      assert changeset.changes == %{content: "ok"}
    end
  end

  describe "update/3 with crafted params" do
    test "does not re-attribute, re-link or change the role", %{
      viewer: viewer,
      victim: victim,
      session: session,
      other_session: other,
      album: album
    } do
      {:ok, review} = Reviews.create(viewer, %{"content" => "mine"}, %{role: :viewer, session_id: session.id, album_id: album.id})

      crafted = %{
        "content" => "edited",
        "user_id" => victim.id,
        "session_id" => other.id,
        "album_id" => 0,
        "role" => "streamer"
      }

      assert {:ok, updated} = Reviews.update(review, crafted)
      assert updated.content == "edited"
      assert updated.user_id == viewer.id
      assert updated.session_id == session.id
      assert updated.album_id == album.id
      assert updated.role == :viewer
    end

    test "trusted links can link an album review to a session", %{viewer: viewer, session: session, album: album} do
      {:ok, review} = Reviews.create(viewer, %{"content" => "mine"}, %{album_id: album.id})

      assert {:ok, updated} = Reviews.update(review, %{"content" => "x"}, %{role: :viewer, session_id: session.id})
      assert updated.session_id == session.id
      assert updated.role == :viewer
    end
  end

  describe "create/3 with crafted params" do
    test "client role, user_id and session_id are dropped when links are given", %{
      viewer: viewer,
      victim: victim,
      session: session,
      other_session: other,
      album: album
    } do
      crafted = %{
        "content" => "hi",
        "role" => "streamer",
        "user_id" => victim.id,
        "session_id" => other.id,
        "album_id" => album.id
      }

      assert {:ok, review} = Reviews.create(viewer, crafted, %{role: :viewer, session_id: session.id, album_id: album.id})
      assert review.user_id == viewer.id
      assert review.session_id == session.id
      assert review.role == :viewer
    end

    test "fails without any trusted target when links are given", %{viewer: viewer, session: session} do
      assert {:error, changeset} = Reviews.create(viewer, %{"content" => "hi", "session_id" => session.id}, %{})
      assert %{base: [_]} = errors_on(changeset)
    end
  end
end
