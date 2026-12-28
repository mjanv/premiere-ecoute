defmodule PremiereEcouteWeb.Static.LegalTest do
  use PremiereEcouteWeb.ConnCase, async: true

  alias PremiereEcoute.Accounts.LegalDocument
  alias PremiereEcouteWeb.Static.Legal

  describe "document/1" do
    test "retrieves an existing legal document" do
      document = Legal.document(:terms)

      assert %LegalDocument{
               id: "terms",
               version: "1.2",
               date: "2026-12-28",
               title: "Conditions générales d'utilisation",
               body: _
             } = document
    end

    test "retrieves the translation of a document" do
      assert %LegalDocument{id: "terms", language: "en", title: "Terms of Use"} = Legal.document(:terms, "en")
    end

    test "falls back to French without a translation" do
      assert %LegalDocument{id: "podcast_policy", language: "fr"} = Legal.document(:podcast_policy, "en")
    end

    test "keeps the translations at the version and structure of the French documents" do
      for %LegalDocument{language: "en"} = translation <- Legal.documents() do
        french = Enum.find(Legal.documents(), &(&1.id == translation.id and &1.language == "fr"))

        assert {translation.version, translation.date} == {french.version, french.date}
        assert length(translation.toc) == length(french.toc)
      end
    end
  end
end
