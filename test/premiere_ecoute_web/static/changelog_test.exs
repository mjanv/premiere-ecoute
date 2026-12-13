defmodule PremiereEcouteWeb.Static.ChangelogTest do
  use ExUnit.Case, async: true

  alias PremiereEcoute.Changelog.Entry
  alias PremiereEcoute.Changelog.Entry.Item
  alias PremiereEcouteWeb.Static.Changelog

  @attrs %{title: "November 2026", date: "2026-11-30"}

  describe "Entry.build/3" do
    test "builds one item per bullet with its kind, audiences, title and text" do
      body = """

      * [Feature][Viewer] **Your Wrapped 2026** - Relive your year of votes.
      * [Fix][Streamer][Viewer] **Faster pages** - Pages load quickly.
      """

      entry = Entry.build("priv/changelog/2026-11.md", @attrs, body)

      assert %Entry{id: "2026-11", title: "November 2026", date: "2026-11-30"} = entry

      assert [
               %Item{
                 kind: :feature,
                 audiences: [:viewer],
                 title: "Your Wrapped 2026",
                 text: "Relive your year of votes.",
                 details: nil
               },
               %Item{
                 kind: :fix,
                 audiences: [:streamer, :viewer],
                 title: "Faster pages",
                 text: "Pages load quickly.",
                 details: nil
               }
             ] = entry.items
    end

    test "accepts labels in any order" do
      entry = Entry.build("x.md", @attrs, "* [Streamer][Improvement] **Title** - Text.\n")

      assert [%Item{kind: :improvement, audiences: [:streamer]}] = entry.items
    end

    test "orders items features first, then improvements, then fixes" do
      body = """
      * [Fix][Viewer] **C** - c
      * [Feature][Viewer] **A** - a
      * [Improvement][Viewer] **B** - b
      """

      entry = Entry.build("x.md", @attrs, body)

      assert Enum.map(entry.items, & &1.title) == ["A", "B", "C"]
    end

    test "gives each item an id from its month and title" do
      entry = Entry.build("2026-11.md", @attrs, "* [Feature][Viewer] **Your Wrapped 2026!** - Text.\n")

      assert [%Item{id: "2026-11-your-wrapped-2026"}] = entry.items
    end

    test "turns the indented block under a bullet into HTML details" do
      body = """
      * [Feature][Viewer] **Wrapped** - Short text.

        A longer explanation with **bold** words.

        ![The recap](/images/changelog/recap.png)

      * [Fix][Viewer] **Other** - No details.
      """

      entry = Entry.build("x.md", @attrs, body)

      assert [%Item{title: "Wrapped", details: details}, %Item{title: "Other", details: nil}] = entry.items
      assert details =~ "<p>A longer explanation with <strong>bold</strong> words.</p>"
      assert details =~ ~s(<img src="/images/changelog/recap.png" alt="The recap" />)
    end

    test "keeps raw HTML such as videos in details" do
      body = """
      * [Feature][Viewer] **Wrapped** - Short text.

        <video src="/images/changelog/demo.webm" controls></video>
      """

      [%Item{details: details}] = Entry.build("x.md", @attrs, body).items

      assert details =~ ~s(<video src="/images/changelog/demo.webm" controls></video>)
    end

    test "raises on a bullet without a kind" do
      assert_raise ArgumentError, ~r/x\.md.*kind/s, fn ->
        Entry.build("x.md", @attrs, "* [Viewer] **Title** - Text.\n")
      end
    end

    test "raises on a bullet without an audience" do
      assert_raise ArgumentError, ~r/x\.md.*audience/s, fn ->
        Entry.build("x.md", @attrs, "* [Feature] **Title** - Text.\n")
      end
    end

    test "raises on an unknown label" do
      assert_raise ArgumentError, ~r/x\.md.*Everyone/s, fn ->
        Entry.build("x.md", @attrs, "* [Feature][Everyone] **Title** - Text.\n")
      end
    end

    test "raises on a bullet that is not `**Title** - text`" do
      assert_raise ArgumentError, ~r/x\.md/, fn ->
        Entry.build("x.md", @attrs, "* [Feature][Viewer] No title here\n")
      end
    end
  end

  test "all_entries/0 lists the newest month first" do
    ids = Enum.map(Changelog.all_entries(), & &1.id)

    assert ids == Enum.sort(ids, :desc)
  end

  test "published entries all have items" do
    for entry <- Changelog.all_entries() do
      assert entry.items != [], "#{entry.id} has no items"
    end
  end
end
