# Runs inside the dev node, see setup.exs. Only touches the user it is given, "backlog_e2e*".
alias PremiereEcoute.Accounts
alias PremiereEcoute.Accounts.User
alias PremiereEcoute.Discography.Album
alias PremiereEcoute.Discography.Artist
alias PremiereEcoute.Repo
alias PremiereEcoute.Sessions.Backlog.Entry
alias PremiereEcoute.Sessions.Backlog
alias PremiereEcoute.Sessions.ListeningSession

import Ecto.Query

if Mix.env() != :dev, do: raise("only for the dev environment")

# Nothing goes to Spotify, nor to Twitch
base = "http://127.0.0.1:#{port}"
env = Application.get_env(:premiere_ecoute, PremiereEcoute.Apis)
env = env |> put_in([:spotify, :urls], api: base, accounts: base) |> put_in([:twitch, :urls, :accounts], base)
Application.put_env(:premiere_ecoute, PremiereEcoute.Apis, env)

user =
  case Repo.get_by(User, username: name) do
    nil ->
      tokens = %{access_token: "fake", refresh_token: "fake", expires_in: 31_536_000}

      {:ok, user} =
        Accounts.Services.AccountRegistration.register_twitch_user(
          Map.merge(tokens, %{user_id: name, email: "#{name}@provider.fr", username: name, display_name: "Backlog", broadcaster_type: "partner"}),
          "password-e2e"
        )

      {:ok, _} = User.create_token(user, :spotify, Map.merge(tokens, %{user_id: name, username: name}))
      user |> Ecto.Changeset.change(confirmed_at: DateTime.utc_now(:second)) |> Repo.update!()

    user ->
      user
  end

PremiereEcouteCore.FeatureFlag.enable(:backlog, for_actor: user)
{:ok, user} = Backlog.open_submissions(user, true)
{:ok, user} = Backlog.publish_planning(user, false)
Repo.delete_all(from(s in ListeningSession, where: s.user_id == ^user.id))
Repo.delete_all(from(p in Entry, where: p.user_id == ^user.id))

today = Date.utc_today()
albums = Jason.decode!(albums)
entry = fn a -> %{album_id: a["id"], name: a["name"], artist: a["artist"], cover_url: a["cover_url"], release_date: Date.from_iso8601!(a["release_date"])} end

add = fn attrs, day ->
  {:ok, pick} = Backlog.add_entry(user.id, attrs)
  if day, do: {:ok, _} = Backlog.plan_entry(user.id, pick.id, day)
  pick
end

listened = fn a, day ->
  pick = add.(entry.(a), nil)
  tracks = for n <- 1..a["total_tracks"], do: %Album.Track{provider_ids: %{spotify: "#{a["id"]}-#{n}"}, name: "Track #{n}", track_number: n, duration_ms: 200_000}

  {:ok, album} =
    Album.create_if_not_exists(%Album{
      provider_ids: %{spotify: a["id"]},
      name: a["name"],
      cover_url: a["cover_url"],
      total_tracks: a["total_tracks"],
      release_date: Date.from_iso8601!(a["release_date"]),
      artists: [%Artist{name: a["artist"]}],
      tracks: tracks
    })

  at = DateTime.new!(day, ~T[20:00:00])

  session =
    Repo.insert!(%ListeningSession{user_id: user.id, album_id: album.id, source: :album, status: :stopped, share_token: "#{name}-#{a["id"]}", visibility: :public, started_at: at, ended_at: DateTime.add(at, 2, :hour), vote_options: Enum.map(0..10, &to_string/1)})

  pick |> Ecto.Changeset.change(session_id: session.id) |> Repo.update!()
end

by_name = Map.new(albums, &{&1["name"], &1})

case scenario do
  "empty" ->
    :ok

  "usual" ->
    for {title, ago} <- [{"Discovery", 2}, {"LUX", 9}, {"Brol", 16}, {"BUBBA", 23}], do: listened.(by_name[title], Date.add(today, -ago))

    for title <- ["Hyperdrama", "HIT ME HARD AND SOFT", "The Black Parade", "Trying Times", "petal rock black", "COME CLOSER", "Fine Line"],
        do: add.(entry.(by_name[title]), nil)

    add.(entry.(by_name["Distracted"]), Date.add(today, -1))
    add.(entry.(by_name["The Mountain"]), today)
    add.(entry.(by_name["99.9%"]), Date.add(today, 4))
    add.(entry.(by_name["Woman"]), Date.add(today, 4))
    add.(%{artist: "Gorillaz", name: "The Mountain, Part Two", release: to_string(Date.add(today, 15)), cover_url: nil}, Date.add(today, 11))
    {:ok, _} = Backlog.add_viewer_entry(user.id, entry.(by_name["Industry Plant"] || by_name["industry plant"]), "zedd_le_chat")
    add.(%{artist: "Stromae", name: "Quatre", release: "#{today.year}-05-14", release_estimated: true}, nil)
    add.(%{artist: "Adele", name: "35", release: "#{today.year}-Q2"}, nil)
    add.(%{artist: "RAYE", release: "#{today.year}", cover_url: by_name["THIS MUSIC MAY CONTAIN HOPE."]["cover_url"]}, nil)
    add.(%{artist: "Frank Ocean"}, nil)

  "full" ->
    # A month with more than 30 covers, several a day
    month = Date.beginning_of_month(today)
    days = Date.range(month, Date.end_of_month(month)) |> Enum.reject(&(Date.compare(&1, today) == :lt))
    counts = Stream.cycle([1, 2, 1, 3, 1, 1, 5, 2, 1, 1, 4])

    days
    |> Enum.zip(counts)
    |> Enum.flat_map(fn {day, count} -> List.duplicate(day, count) end)
    |> Enum.zip(albums)
    |> Enum.each(fn {day, album} -> add.(entry.(album), day) end)
end

"#{scenario}: #{Backlog.count_for_user(user.id)} entries for #{name}"
