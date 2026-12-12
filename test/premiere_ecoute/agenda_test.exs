defmodule PremiereEcoute.AgendaTest do
  use PremiereEcoute.DataCase, async: true

  alias PremiereEcoute.Agenda
  alias PremiereEcoute.Events.SaleCreated
  alias PremiereEcoute.Events.SaleDeleted
  alias PremiereEcoute.Events.SaleReverted
  alias PremiereEcoute.Events.SaleUpdated
  alias PremiereEcoute.Events.Store

  setup do
    {:ok, user: user_fixture(%{role: :viewer})}
  end

  defp sale_attrs(attrs \\ %{}) do
    Map.merge(
      %{
        timezone: "Europe/Paris",
        artists: [%{name: "Daft Punk"}],
        shows: [%{date: ~D[2027-06-12], venue: "Stade de France", city: "Saint-Denis", country: "FR"}],
        phases: [
          %{kind: :presale, opens_at: ~U[2027-01-10 09:00:00Z], url: "https://www.ticketmaster.fr/fr/presale"},
          %{kind: :general, opens_at: ~U[2027-01-12 09:00:00Z], url: "https://www.ticketmaster.fr/fr/general"}
        ]
      },
      attrs
    )
  end

  describe "create_sale/2" do
    test "stores the sale with its creator and records SaleCreated", %{user: user} do
      assert {:ok, sale} = Agenda.create_sale(user, sale_attrs())

      assert sale.user_id == user.id
      assert [%{name: "Daft Punk"}] = sale.artists
      assert [%{kind: :presale}, %{kind: :general}] = sale.phases
      assert Agenda.get_sale(sale.id).id == sale.id

      assert [%SaleCreated{id: id, user_id: user_id}] = Store.read("sale-#{sale.id}")
      assert {id, user_id} == {sale.id, user.id}
    end

    test "derives phase status from its opening and platform from its url", %{user: user} do
      phases = [
        %{kind: :presale, opens_at: ~U[2027-01-10 09:00:00Z], url: "https://www.ticketmaster.fr/fr/manifestation/x"},
        %{kind: :general, url: "https://billets.example.com/x"}
      ]

      assert {:ok, sale} = Agenda.create_sale(user, sale_attrs(%{phases: phases}))

      assert [
               %{status: :scheduled, platform: "Ticketmaster"},
               %{status: :announced, platform: "billets.example.com"}
             ] = sale.phases
    end

    test "normalises show cities", %{user: user} do
      shows = [%{date: ~D[2027-06-12], city: "  Paris "}]

      assert {:ok, %{shows: [%{city: "paris"}]}} = Agenda.create_sale(user, sale_attrs(%{shows: shows}))
    end

    test "accepts form params, with phase times typed as wall-clock times in the sale's zone", %{user: user} do
      params = %{
        "user_id" => "999999",
        "timezone" => "Europe/Paris",
        "artists" => %{"0" => %{"name" => "Daft Punk"}},
        "phases" => %{
          "0" => %{
            "kind" => "presale",
            "url" => "https://a.fr",
            "opens_at_local" => "2027-01-10T10:00",
            "closes_at_local" => ""
          }
        }
      }

      assert {:ok, sale} = Agenda.create_sale(user, params)

      assert sale.user_id == user.id
      assert [%{opens_at: ~U[2027-01-10 09:00:00Z], closes_at: nil}] = sale.phases
    end

    test "reports a closing before the opening on the wall-clock field", %{user: user} do
      phases = %{
        "0" => %{
          "kind" => "general",
          "url" => "https://a.fr",
          "opens_at_local" => "2027-01-10T10:00",
          "closes_at_local" => "2027-01-10T09:00"
        }
      }

      assert {:error, changeset} =
               Agenda.create_sale(user, %{
                 "timezone" => "Europe/Paris",
                 "artists" => %{"0" => %{"name" => "X"}},
                 "phases" => phases
               })

      assert %{phases: [%{closes_at_local: [_]}]} = errors_on(changeset)
    end

    test "requires at least one artist and one phase", %{user: user} do
      assert {:error, changeset} = Agenda.create_sale(user, sale_attrs(%{artists: [], phases: []}))

      assert %{artists: [_], phases: [_]} = errors_on(changeset)
    end

    test "rejects a phase without an http(s) url", %{user: user} do
      phases = [%{kind: :general, url: "ftp://tickets.example.com"}]

      assert {:error, changeset} = Agenda.create_sale(user, sale_attrs(%{phases: phases}))
      assert %{phases: [%{url: [_]}]} = errors_on(changeset)
    end

    test "rejects a phase closing before it opens", %{user: user} do
      phases = [%{kind: :general, url: "https://a.fr", opens_at: ~U[2027-01-12 09:00:00Z], closes_at: ~U[2027-01-11 09:00:00Z]}]

      assert {:error, changeset} = Agenda.create_sale(user, sale_attrs(%{phases: phases}))
      assert %{phases: [%{closes_at: [_]}]} = errors_on(changeset)
    end
  end

  describe "update_sale/3" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale}
    end

    test "is forbidden to anyone but the creator", %{sale: sale} do
      other = user_fixture(%{role: :viewer})

      assert {:error, :forbidden} = Agenda.update_sale(other, sale, %{timezone: "Europe/London"})
      assert Agenda.get_sale(sale.id).timezone == "Europe/Paris"
    end

    test "lets the creator fill in a date learned later", %{user: user, sale: sale} do
      phases = [%{kind: :general, url: "https://www.ticketmaster.fr/fr/general", opens_at: ~U[2027-02-01 09:00:00Z]}]

      assert {:ok, updated} = Agenda.update_sale(user, sale, %{phases: phases})
      assert [%{status: :scheduled, opens_at: ~U[2027-02-01 09:00:00Z]}] = Agenda.get_sale(updated.id).phases
    end

    test "records the changed fields as [old, new]", %{user: user, sale: sale} do
      assert {:ok, _} = Agenda.update_sale(user, sale, %{timezone: "Europe/London"})

      assert [%SaleCreated{}, %SaleUpdated{user_id: user_id, changes: changes}] = Store.read("sale-#{sale.id}")
      assert user_id == user.id
      assert changes == %{timezone: ["Europe/Paris", "Europe/London"]}
    end

    test "records the whole old and new list when a phase changes", %{user: user, sale: sale} do
      [presale, general] = sale_attrs().phases
      phases = [presale, %{general | opens_at: ~U[2027-01-13 09:00:00Z]}]

      assert {:ok, _} = Agenda.update_sale(user, sale, %{phases: phases})

      assert %SaleUpdated{changes: %{phases: [old, new]} = changes} = Store.last("sale-#{sale.id}")
      assert Map.keys(changes) == [:phases]
      assert [_, %{"opens_at" => "2027-01-12T09:00:00Z"}] = old
      assert [_, %{"opens_at" => "2027-01-13T09:00:00Z"}] = new
    end

    test "writes nothing when nothing changes", %{user: user, sale: sale} do
      assert {:ok, _} = Agenda.update_sale(user, sale, sale_attrs())

      assert [%SaleCreated{}] = Store.read("sale-#{sale.id}")
    end
  end

  describe "phase_state/3" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale, presale: Enum.at(sale.phases, 0), general: Enum.at(sale.phases, 1)}
    end

    test "a presale with no closing time closes when the general sale opens", %{sale: sale, presale: presale} do
      assert Agenda.phase_state(sale, presale, ~U[2027-01-10 08:59:59Z]) == :upcoming
      assert Agenda.phase_state(sale, presale, ~U[2027-01-10 09:00:00Z]) == :open
      assert Agenda.phase_state(sale, presale, ~U[2027-01-12 09:00:00Z]) == :closed
    end

    test "a phase closes at its closing time", %{user: user} do
      phases = [%{kind: :presale, url: "https://a.fr", opens_at: ~U[2027-01-10 09:00:00Z], closes_at: ~U[2027-01-10 18:00:00Z]}]
      {:ok, %{phases: [presale]} = sale} = Agenda.create_sale(user, sale_attrs(%{phases: phases}))

      assert Agenda.phase_state(sale, presale, ~U[2027-01-10 17:59:59Z]) == :open
      assert Agenda.phase_state(sale, presale, ~U[2027-01-10 18:00:00Z]) == :closed
    end

    test "the last phase stays open until the day of its last show has passed, in the sale's zone",
         %{sale: sale, general: general} do
      # last show on 2027-06-12, Paris is UTC+2 in June
      assert Agenda.phase_state(sale, general, ~U[2027-06-12 21:59:59Z]) == :open
      assert Agenda.phase_state(sale, general, ~U[2027-06-12 22:00:00Z]) == :closed
    end

    test "the last phase of a sale without shows never closes by itself", %{user: user} do
      {:ok, %{phases: [_, general]} = sale} = Agenda.create_sale(user, sale_attrs(%{shows: []}))

      assert Agenda.phase_state(sale, general, ~U[2100-01-01 00:00:00Z]) == :open
    end

    test "undated and cancelled phases keep their stored status", %{sale: sale, general: general} do
      assert Agenda.phase_state(sale, %{general | opens_at: nil, status: :announced}, ~U[2027-01-01 00:00:00Z]) == :announced
      assert Agenda.phase_state(sale, %{general | status: :cancelled}, ~U[2027-01-13 00:00:00Z]) == :cancelled
    end
  end

  describe "sale_state/2" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale}
    end

    test "follows its phases over time", %{sale: sale} do
      assert Agenda.sale_state(sale, ~U[2027-01-01 00:00:00Z]) == :upcoming
      assert Agenda.sale_state(sale, ~U[2027-01-11 00:00:00Z]) == :open
      assert Agenda.sale_state(sale, ~U[2027-06-13 00:00:00Z]) == :closed
    end

    test "is announced while its only phases have no date", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs(%{phases: [%{kind: :general, url: "https://a.fr"}]}))

      assert Agenda.sale_state(sale, ~U[2027-01-01 00:00:00Z]) == :announced
    end

    test "ignores cancelled phases, and is cancelled when all of them are", %{sale: sale} do
      [presale, general] = sale.phases

      assert Agenda.sale_state(%{sale | phases: [%{presale | status: :cancelled}, general]}, ~U[2027-01-11 00:00:00Z]) ==
               :upcoming

      assert Agenda.sale_state(%{sale | phases: Enum.map(sale.phases, &%{&1 | status: :cancelled})}, ~U[2027-01-11 00:00:00Z]) ==
               :cancelled
    end
  end

  describe "list_sales/2" do
    @now ~U[2027-01-11 00:00:00Z]

    defp phase(opens_at), do: %{kind: :general, url: "https://a.fr", opens_at: opens_at}

    defp sale!(user, artist, phases, attrs \\ %{}) do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs(Map.merge(%{artists: [%{name: artist}], phases: phases}, attrs)))
      sale
    end

    defp names(sales), do: Enum.map(sales, fn %{artists: [%{name: name} | _]} -> name end)

    test "lists open sales, then upcoming ones by next opening, then announced ones", %{user: user} do
      sale!(user, "Later", [phase(~U[2027-03-01 09:00:00Z])])
      sale!(user, "Undated", [phase(nil)])
      sale!(user, "Open", [phase(~U[2027-01-10 09:00:00Z])])
      sale!(user, "Sooner", [phase(~U[2027-02-01 09:00:00Z])])
      sale!(user, "Closed", [phase(~U[2026-01-01 09:00:00Z])], %{shows: [%{date: ~D[2026-02-01]}]})
      sale!(user, "Cancelled", [Map.put(phase(~U[2027-02-01 09:00:00Z]), :status, :cancelled)])

      assert names(Agenda.list_sales(%{}, @now)) == ["Open", "Sooner", "Later", "Undated"]
    end

    test "shows closed or cancelled sales when the state filter asks for them", %{user: user} do
      sale!(user, "Open", [phase(~U[2027-01-10 09:00:00Z])])
      sale!(user, "Closed", [phase(~U[2026-01-01 09:00:00Z])], %{shows: [%{date: ~D[2026-02-01]}]})

      assert names(Agenda.list_sales(%{state: :closed}, @now)) == ["Closed"]
    end
  end

  describe "cancel_sale/2" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale}
    end

    test "cancels every phase and records it as an update", %{user: user, sale: sale} do
      assert {:ok, cancelled} = Agenda.cancel_sale(user, sale)

      assert Enum.all?(cancelled.phases, &(&1.status == :cancelled))
      assert Agenda.sale_state(cancelled, ~U[2027-01-11 00:00:00Z]) == :cancelled
      assert %SaleUpdated{changes: %{phases: _}} = Store.last("sale-#{sale.id}")
    end

    test "is forbidden to anyone but the creator", %{sale: sale} do
      assert {:error, :forbidden} = Agenda.cancel_sale(user_fixture(%{role: :viewer}), sale)
    end
  end

  describe "delete_sale/2" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale}
    end

    test "hides the sale and records SaleDeleted", %{user: user, sale: sale} do
      assert {:ok, _} = Agenda.delete_sale(user, sale)

      assert Agenda.get_sale(sale.id) == nil
      assert Agenda.list_sales(%{}, ~U[2027-01-11 00:00:00Z]) == []
      assert %SaleDeleted{id: id, user_id: user_id} = Store.last("sale-#{sale.id}")
      assert {id, user_id} == {sale.id, user.id}
    end

    test "is forbidden to anyone but the creator", %{sale: sale} do
      assert {:error, :forbidden} = Agenda.delete_sale(user_fixture(%{role: :viewer}), sale)
      assert Agenda.get_sale(sale.id)
    end
  end

  describe "revert_sale/2" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale}
    end

    test "undoes the latest update, phase datetimes included, and records SaleReverted", %{user: user, sale: sale} do
      [presale, general] = sale_attrs().phases
      {:ok, updated} = Agenda.update_sale(user, sale, %{phases: [presale, %{general | opens_at: ~U[2027-01-13 09:00:00Z]}]})
      %{event_id: update_id} = List.last(Store.read("sale-#{sale.id}", :raw))

      assert {:ok, reverted} = Agenda.revert_sale(user, updated)

      assert reverted.phases == sale.phases
      assert Agenda.get_sale(sale.id).phases == sale.phases
      assert %SaleReverted{user_id: user_id, event_id: ^update_id} = Store.last("sale-#{sale.id}")
      assert user_id == user.id
    end

    test "steps further back when repeated", %{user: user, sale: sale} do
      {:ok, sale} = Agenda.update_sale(user, sale, %{timezone: "Europe/London"})
      {:ok, sale} = Agenda.update_sale(user, sale, %{timezone: "Europe/Berlin"})

      assert {:ok, %{timezone: "Europe/London"} = sale} = Agenda.revert_sale(user, sale)
      assert {:ok, %{timezone: "Europe/Paris"} = sale} = Agenda.revert_sale(user, sale)
      assert {:error, :nothing_to_revert} = Agenda.revert_sale(user, sale)
    end

    test "restores a deleted sale", %{user: user, sale: sale} do
      {:ok, deleted} = Agenda.delete_sale(user, sale)

      assert {:ok, _} = Agenda.revert_sale(user, deleted)
      assert Agenda.get_sale(sale.id)
    end

    test "is forbidden to anyone but the creator", %{user: user, sale: sale} do
      {:ok, sale} = Agenda.update_sale(user, sale, %{timezone: "Europe/London"})

      assert {:error, :forbidden} = Agenda.revert_sale(user_fixture(%{role: :viewer}), sale)
    end
  end

  describe "bookmarks" do
    @now ~U[2027-01-11 00:00:00Z]

    test "bookmarking twice keeps one bookmark, unbookmarking removes it", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())

      assert {:ok, _} = Agenda.bookmark(user, sale)
      assert {:ok, _} = Agenda.bookmark(user, sale)
      assert [open: [%{id: id}], upcoming: [], announced: [], closed: []] = Agenda.list_bookmarks(user, @now)
      assert id == sale.id

      assert {:ok, _} = Agenda.unbookmark(user, sale)
      assert [open: [], upcoming: [], announced: [], closed: []] = Agenda.list_bookmarks(user, @now)
    end

    test "lists the user's bookmarked sales grouped by state, closed and cancelled together", %{user: user} do
      other = user_fixture(%{role: :viewer})
      phase = fn opens_at -> [%{kind: :general, url: "https://a.fr", opens_at: opens_at}] end

      {:ok, open} = Agenda.create_sale(user, sale_attrs(%{phases: phase.(~U[2027-01-10 09:00:00Z])}))
      {:ok, later} = Agenda.create_sale(user, sale_attrs(%{phases: phase.(~U[2027-03-01 09:00:00Z])}))
      {:ok, sooner} = Agenda.create_sale(user, sale_attrs(%{phases: phase.(~U[2027-02-01 09:00:00Z])}))
      {:ok, undated} = Agenda.create_sale(user, sale_attrs(%{phases: phase.(nil)}))
      {:ok, cancelled} = Agenda.create_sale(user, sale_attrs())
      {:ok, cancelled} = Agenda.cancel_sale(user, cancelled)
      {:ok, not_mine} = Agenda.create_sale(user, sale_attrs())

      for sale <- [open, later, sooner, undated, cancelled], do: Agenda.bookmark(user, sale)
      Agenda.bookmark(other, not_mine)

      ids = fn sales -> Enum.map(sales, & &1.id) end

      assert [open: o, upcoming: u, announced: a, closed: c] = Agenda.list_bookmarks(user, @now)
      assert {ids.(o), ids.(u), ids.(a), ids.(c)} == {[open.id], [sooner.id, later.id], [undated.id], [cancelled.id]}
    end

    test "hides bookmarks of a deleted sale until it is restored", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      Agenda.bookmark(user, sale)

      {:ok, deleted} = Agenda.delete_sale(user, sale)
      assert [open: [], upcoming: [], announced: [], closed: []] = Agenda.list_bookmarks(user, @now)

      {:ok, _} = Agenda.revert_sale(user, deleted)
      assert [open: [_], upcoming: [], announced: [], closed: []] = Agenda.list_bookmarks(user, @now)
    end
  end

  describe "current_phase/2" do
    setup %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, sale: sale}
    end

    test "is the open phase, else the next one to open, else the last one", %{sale: sale} do
      assert {%{kind: :presale}, :upcoming} = Agenda.current_phase(sale, ~U[2027-01-01 00:00:00Z])
      assert {%{kind: :presale}, :open} = Agenda.current_phase(sale, ~U[2027-01-11 00:00:00Z])
      assert {%{kind: :general}, :open} = Agenda.current_phase(sale, ~U[2027-01-13 00:00:00Z])
      assert {%{kind: :general}, :closed} = Agenda.current_phase(sale, ~U[2027-07-01 00:00:00Z])
    end

    test "is an announced phase when no phase has a date", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs(%{phases: [%{kind: :general, url: "https://a.fr"}]}))

      assert {%{kind: :general}, :announced} = Agenda.current_phase(sale, ~U[2027-01-01 00:00:00Z])
    end
  end

  describe "closes_at/2" do
    test "is the explicit closing time, else the next opening, else the end of the last show day", %{user: user} do
      {:ok, %{phases: [presale, general]} = sale} = Agenda.create_sale(user, sale_attrs())

      assert Agenda.closes_at(sale, presale) == ~U[2027-01-12 09:00:00Z]
      assert Agenda.closes_at(sale, general) == ~U[2027-06-12 22:00:00Z]
      assert Agenda.closes_at(sale, %{general | closes_at: ~U[2027-02-01 00:00:00Z]}) == ~U[2027-02-01 00:00:00Z]
    end
  end

  describe "openings/2" do
    test "lists dated, non-cancelled phase openings within a range, soonest first", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())

      {:ok, _} =
        Agenda.create_sale(
          user,
          sale_attrs(%{
            artists: [%{name: "Justice"}],
            phases: [
              %{kind: :general, url: "https://a.fr", opens_at: ~U[2027-01-11 09:00:00Z], status: :cancelled},
              %{kind: :presale, url: "https://a.fr"}
            ]
          })
        )

      assert [%{sale: %{id: id}, phase: %{kind: :general}, at: ~U[2027-01-12 09:00:00Z]}] =
               Agenda.openings(~U[2027-01-11 00:00:00Z], ~U[2027-02-01 00:00:00Z])

      assert id == sale.id
      assert [_, _] = Agenda.openings(~U[2027-01-01 00:00:00Z], ~U[2027-02-01 00:00:00Z])
    end
  end

  describe "live_openings/3" do
    test "keeps the openings of the range that are upcoming or open at a given time", %{user: user} do
      {:ok, _} = Agenda.create_sale(user, sale_attrs())

      {:ok, _} =
        Agenda.create_sale(
          user,
          sale_attrs(%{
            artists: [%{name: "Justice"}],
            phases: [%{kind: :fan_club, url: "https://a.fr", opens_at: ~U[2027-01-20 09:00:00Z]}]
          })
        )

      # 11 January: the presale is open, the general sale and Justice are upcoming
      assert [%{phase: %{kind: :presale}}, %{phase: %{kind: :general}}, %{phase: %{kind: :fan_club}}] =
               Agenda.live_openings(~U[2027-01-01 00:00:00Z], ~U[2027-02-01 00:00:00Z], ~U[2027-01-11 00:00:00Z])

      # 13 January: the general sale opening closed the presale
      assert [%{phase: %{kind: :general}}, %{phase: %{kind: :fan_club}}] =
               Agenda.live_openings(~U[2027-01-01 00:00:00Z], ~U[2027-02-01 00:00:00Z], ~U[2027-01-13 00:00:00Z])
    end
  end

  describe "announced/0" do
    test "lists sales that still have an undated phase", %{user: user} do
      {:ok, _} = Agenda.create_sale(user, sale_attrs())
      {:ok, undated} = Agenda.create_sale(user, sale_attrs(%{phases: [%{kind: :general, url: "https://a.fr"}]}))

      assert [%{sale: %{id: id}, phase: %{kind: :general}}] = Agenda.announced()
      assert id == undated.id
    end
  end

  describe "get_sale/2" do
    test "returns a deleted sale to its creator only, with the creator loaded", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, _} = Agenda.delete_sale(user, sale)

      assert %{id: id, user: %{id: user_id}} = Agenda.get_sale(sale.id, user)
      assert {id, user_id} == {sale.id, user.id}
      assert Agenda.get_sale(sale.id, user_fixture(%{role: :viewer})) == nil
      assert Agenda.get_sale(sale.id, nil) == nil
    end
  end

  describe "bookmarked_sale_ids/1" do
    test "is the set of sales the user bookmarked", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())
      {:ok, other} = Agenda.create_sale(user, sale_attrs())
      Agenda.bookmark(user, sale)
      Agenda.bookmark(user_fixture(%{role: :viewer}), other)

      assert Agenda.bookmarked_sale_ids(user) == MapSet.new([sale.id])
      assert Agenda.bookmarked_sale_ids(nil) == MapSet.new()
    end
  end

  describe "bookmarked?/2" do
    test "tells whether the user bookmarked the sale", %{user: user} do
      {:ok, sale} = Agenda.create_sale(user, sale_attrs())

      refute Agenda.bookmarked?(user, sale)
      Agenda.bookmark(user, sale)
      assert Agenda.bookmarked?(user, sale)
      refute Agenda.bookmarked?(nil, sale)
    end
  end
end
