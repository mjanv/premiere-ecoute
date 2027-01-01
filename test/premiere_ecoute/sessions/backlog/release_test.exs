defmodule PremiereEcoute.Sessions.Backlog.ReleaseTest do
  use ExUnit.Case, async: true

  alias PremiereEcoute.Sessions.Backlog.Release

  describe "parse/1" do
    test "keeps the precision it was given" do
      assert Release.parse("2027-05-14") == {:ok, {~D[2027-05-14], :day}}
      assert Release.parse("2027-05") == {:ok, {~D[2027-05-01], :month}}
      assert Release.parse("2027-Q2") == {:ok, {~D[2027-04-01], :quarter}}
      assert Release.parse("2027") == {:ok, {~D[2027-01-01], :year}}
    end

    test "nothing is an unknown release" do
      assert Release.parse(nil) == {:ok, {nil, :unknown}}
      assert Release.parse("  ") == {:ok, {nil, :unknown}}
    end

    test "refuses anything else" do
      for text <- ["spring 2027", "2027-13", "2027-02-30", "2027-Q5", "27", "2027-5", "2027-05-14T00:00:00", "0000", 2027] do
        assert Release.parse(text) == {:error, :invalid_release}, "#{inspect(text)} was accepted"
      end
    end
  end

  describe "format/1" do
    test "gives back what was parsed" do
      for text <- ["2027-05-14", "2027-05", "2027-Q2", "2027-Q4", "2027", nil] do
        {:ok, release} = Release.parse(text)
        assert Release.format(release) == text
      end
    end
  end

  describe "last_day/1" do
    test "is the end of the period" do
      assert Release.last_day({~D[2027-05-14], :day}) == ~D[2027-05-14]
      assert Release.last_day({~D[2028-02-01], :month}) == ~D[2028-02-29]
      assert Release.last_day({~D[2027-04-01], :quarter}) == ~D[2027-06-30]
      assert Release.last_day({~D[2027-01-01], :year}) == ~D[2027-12-31]
      assert Release.last_day({nil, :unknown}) == nil
    end
  end

  describe "sort_key/1" do
    test "a period comes after the days in it, and the unknown last" do
      texts = [nil, "2027", "2027-Q2", "2027-06", "2027-06-30", "2027-05-14", "2026-12-01", "2027-07-01"]

      sorted = Enum.sort_by(texts, fn text -> text |> Release.parse() |> elem(1) |> Release.sort_key() end)

      assert sorted == ["2026-12-01", "2027-05-14", "2027-06-30", "2027-06", "2027-Q2", "2027-07-01", "2027", nil]
    end
  end
end
