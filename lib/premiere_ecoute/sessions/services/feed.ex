defmodule PremiereEcoute.Sessions.Services.Feed do
  @moduledoc """
  Renders the listening sessions of a streamer, or of the whole platform, as an RSS 2.0 feed.

  The feed is read by anonymous clients: never pass private sessions. Protected ones are listed, though opening them needs a logged-in user. URLs are injected to keep the builder decoupled from the web router. The `urls` map provides:

    * `:self` - the public URL of this feed (`<atom:link rel="self">`)
    * `:link` - the web page of the channel, readable without an account
    * `:session` - a 1-arity function `session -> retrospective_url`
  """

  alias PremiereEcoute.Accounts.User
  alias PremiereEcoute.Sessions.ListeningSession

  @rss_attrs %{"version" => "2.0", "xmlns:atom" => "http://www.w3.org/2005/Atom"}

  @doc """
  Renders the RSS feed XML of (already filtered) sessions.

  Without a user, the feed is the one of the platform: the sessions need their user loaded, who is named in each item.
  """
  @spec render(User.t() | nil, [ListeningSession.t()], map()) :: String.t()
  def render(%User{username: username}, sessions, urls) do
    channel("#{username} - Premiere Ecoute", "Listening sessions of #{username} on Premiere Ecoute", sessions, urls, &title/1)
  end

  def render(nil, sessions, urls) do
    channel(
      "Premiere Ecoute",
      "Latest listening sessions on Premiere Ecoute",
      sessions,
      urls,
      &"#{&1.user.username}: #{title(&1)}"
    )
  end

  defp channel(title, description, sessions, urls, item_title) do
    elements = [
      {:title, %{}, title},
      {:link, %{}, urls[:link]},
      {:description, %{}, description},
      {"atom:link", %{href: urls[:self], rel: "self", type: "application/rss+xml"}, nil}
    ]

    {:rss, @rss_attrs, [{:channel, %{}, elements ++ Enum.map(sessions, &item(&1, item_title.(&1), urls))}]}
    |> XmlBuilder.document()
    |> XmlBuilder.generate()
  end

  defp item(%ListeningSession{} = session, title, urls) do
    {:item, %{},
     [
       {:title, %{}, title},
       {:link, %{}, urls[:session].(session)},
       {:guid, %{isPermaLink: "false"}, session.share_token},
       {:pubDate, %{}, rfc822(session.ended_at)}
     ]}
  end

  defp title(session) do
    [ListeningSession.artist(session), ListeningSession.title(session)]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join(" - ")
  end

  # RFC-822 date as required by RSS pubDate, e.g. "Wed, 02 Oct 2002 13:00:00 GMT".
  defp rfc822(%DateTime{} = at), do: Calendar.strftime(at, "%a, %d %b %Y %H:%M:%S GMT")
end
