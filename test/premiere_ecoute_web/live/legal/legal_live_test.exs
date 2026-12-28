defmodule PremiereEcouteWeb.Legal.LegalLiveTest do
  use PremiereEcouteWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  for page <- ~w(privacy cookies terms contact podcast) do
    test "GET /legal/#{page} renders for visitors", %{conn: conn} do
      {:ok, view, html} = live(conn, "/legal/#{unquote(page)}")

      # One title for the page, the sections come below it
      assert [_] = html |> LazyHTML.from_document() |> LazyHTML.query("article h1") |> Enum.to_list()
      assert has_element?(view, "footer a[href='/legal/privacy']")
    end
  end

  test "renders for logged-in users", %{conn: conn} do
    conn = log_in_user(conn, user_fixture())

    assert {:ok, _view, _html} = live(conn, ~p"/legal/privacy")
  end

  test "names the browser tab after the document", %{conn: conn} do
    {:ok, view, _html} = conn |> put_req_header("accept-language", "fr") |> live(~p"/legal/terms")

    assert page_title(view) =~ "Conditions générales d'utilisation"
  end

  test "links each entry of the table of contents to its section", %{conn: conn} do
    {:ok, view, _html} = conn |> put_req_header("accept-language", "fr") |> live(~p"/legal/privacy")

    assert has_element?(view, ".legal-toc a[href='#duree-de-conservation']")
    assert has_element?(view, "h2#duree-de-conservation")
  end

  test "has no table of contents on a short page", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/legal/contact")

    refute has_element?(view, ".legal-toc")
  end

  test "marks the current page among the legal pages", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/legal/cookies")

    assert has_element?(view, ".legal-tabs a[aria-current=page][href='/legal/cookies']")
  end

  describe "language" do
    test "is English for visitors who do not speak French", %{conn: conn} do
      {:ok, view, _html} = conn |> put_req_header("accept-language", "it") |> live(~p"/legal/terms")

      assert has_element?(view, "article[lang=en] h1", "Terms of Use")
    end

    test "can be switched", %{conn: conn} do
      {:ok, view, _html} = conn |> put_req_header("accept-language", "en") |> live(~p"/legal/terms")

      view |> element("a", "Lire en français") |> render_click()

      assert_patch(view, "/legal/terms?lang=fr")
      assert has_element?(view, "article[lang=fr] h1", "Conditions générales d'utilisation")
    end

    test "stays French when there is no translation", %{conn: conn} do
      {:ok, view, _html} = conn |> put_req_header("accept-language", "en") |> live(~p"/legal/podcast")

      assert has_element?(view, "article[lang=fr]")
      refute has_element?(view, ".legal-language")
    end
  end
end
