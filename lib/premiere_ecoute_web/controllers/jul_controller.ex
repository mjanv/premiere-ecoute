defmodule PremiereEcouteWeb.JulController do
  @moduledoc """
  Standalone page charting the cumulative unique tracks of the French artist Jul, with albums as events.

  Data comes from two offline MusicBrainz extracts: `priv/data/jul_releases.json` (release groups, used for the
  album events) and `priv/data/jul_tracks.json` (unique tracks, each dated by its first release).
  The page is rendered once, then served from `:persistent_term`.
  """

  use PremiereEcouteWeb, :controller

  alias PremiereEcouteWeb.JulForecast

  @file_path Path.join([__DIR__, "..", "..", "..", "priv", "data", "jul_releases.json"]) |> Path.expand()
  @tracks_path Path.join([__DIR__, "..", "..", "..", "priv", "data", "jul_tracks.json"]) |> Path.expand()
  @external_resource @file_path
  @external_resource @tracks_path

  # partial dates ("2013", "2013-10") are pinned to mid-period
  pin = fn
    <<_::binary-size(4)>> = d -> d <> "-07-01"
    <<_::binary-size(7)>> = d -> d <> "-15"
    d -> d
  end

  @releases @file_path
            |> File.read!()
            |> Jason.decode!()
            |> Enum.filter(&(&1["date"] && &1["type"] == "Album"))
            |> Enum.map(&Map.put(&1, "date", pin.(&1["date"])))
            |> Enum.sort_by(&{&1["date"], &1["title"]})

  # unique singles: single release groups, same title (ignoring case, accents, punctuation) counted once
  @singles @file_path
           |> File.read!()
           |> Jason.decode!()
           |> Enum.filter(&(&1["type"] == "Single"))
           |> Enum.uniq_by(fn x ->
             x["title"] |> String.normalize(:nfd) |> String.replace(~r/[^a-zA-Z0-9]/u, "") |> String.downcase()
           end)
           |> length()

  @track_dates @tracks_path
               |> File.read!()
               |> Jason.decode!()
               |> Enum.map(&pin.(&1["date"]))
               |> Enum.sort()

  @template ~S"""
  <!doctype html><html lang="fr"><head><meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1"><title>Jul : toutes les sorties</title>
  <style>
  html,body{height:100%;margin:0}
  body{background:#12121a;color:#e8e8f0;font:16px/1.5 system-ui,sans-serif;display:flex;flex-direction:column;padding:1rem 1.5rem;box-sizing:border-box}
  h1{margin:0}p{color:#9a9ab0;margin:.25rem 0 .5rem}
  #c{flex:1;min-height:0;position:relative}svg{position:absolute;inset:0;width:100%;height:100%}
  .line{fill:none;stroke:#7c5cff;stroke-width:2.5;stroke-linejoin:round}
  .hb{fill:#fff;opacity:.08;pointer-events:none}
  .fc{fill:none;stroke:#7c5cff;stroke-width:2.5;stroke-dasharray:7 6}.band{fill:#7c5cff;opacity:.16}
  .dot{fill:#ff5c8a;stroke:#12121a;stroke-width:2;cursor:pointer}.dot:hover{fill:#ffd1de}
  .lg{display:flex;gap:1rem;font-size:.9rem;margin-top:.5rem}
  .lg i{display:inline-block;width:.8rem;height:.8rem;border-radius:99px;margin-right:.4rem}
  #tip{position:fixed;pointer-events:none;background:#1e1e2c;border:1px solid #3a3a52;border-radius:6px;padding:.35rem .6rem;font-size:.85rem;display:none;white-space:nowrap;z-index:2}
  #tip small{color:#9a9ab0;display:block}
  #tip .cv,#tip .ph{display:block;width:180px;height:180px;object-fit:cover;border-radius:4px;margin-bottom:.4rem;background:#2a2a3a}
  </style></head><body>
  <h1>Jul : toutes les sorties</h1>
  <p>__TOTAL__ titres, __ALBUMS__ albums, __SINGLES__ singles. Source : MusicBrainz.</p>
  <div id="c"></div>
  <div class="lg"><span><i style="background:#7c5cff"></i>Sorties</span><span><i style="background:#ff5c8a"></i>Albums</span><span><i style="background:#7c5cff;opacity:.5"></i>Prévision</span></div>
  <div id="tip"></div>
  <script>
  const T = __TRACKS__; // sorted ISO dates, one per unique track
  const F = __FORECAST__; // [monthEnd, expected cumulative, low, high]
  const R = __DATA__; // albums: [isoDate, title, mbid]
  const MS = 864e5, M = ["janv.","févr.","mars","avr.","mai","juin","juil.","août","sept.","oct.","nov.","déc."];
  const t = s => Date.parse(s + "T00:00:00Z"), NS = "http://www.w3.org/2000/svg";
  const c = document.getElementById("c"), tip = document.getElementById("tip");
  const tr = T.map((d, i) => ({ t: t(d), n: i + 1 }));
  // an album sits on the line at the track count reached by its release date
  const pts = R.map(([d, title, id]) => { const tt = t(d); let n = 0; while (n < tr.length && tr[n].t <= tt) n++; return { t: tt, d, title, a: true, id, n }; });
  const fc = F.map(([d, m, lo, hi]) => ({ t: t(d), m, lo, hi }));
  const N = tr.length, Y = Math.max(N, ...fc.map(f => f.hi));
  const t0 = tr[0].t, t1 = Math.max(tr[tr.length - 1].t, pts[pts.length - 1].t, ...fc.map(f => f.t));
  function el(n, a, p) { const e = document.createElementNS(NS, n); for (const k in a) e.setAttribute(k, a[k]); (p || svg).appendChild(e); return e; }
  let svg, cur = null;
  const covers = {};
  const url = id => "https://coverartarchive.org/release-group/" + id + "/front-250";
  // load covers one at a time (CAA redirects through archive.org and drops parallel bursts)
  const queue = pts.filter(p => p.a).map(p => p.id);
  function cover(id) {
    return covers[id] ||= { img: new Image(), ok: false, failed: false, tries: 0, cbs: [] };
  }
  function load(id) {
    const c = cover(id);
    if (c.ok || c.failed || c.loading) return;
    c.loading = true; c.tries++;
    c.img = new Image();
    c.img.onload = () => { c.ok = true; c.loading = false; c.cbs.splice(0).forEach(f => f(c)); next(); };
    c.img.onerror = () => { c.loading = false; if (c.tries < 2) { setTimeout(() => load(id), 800); } else { c.failed = true; c.cbs.splice(0).forEach(f => f(c)); next(); } };
    c.img.src = url(id);
  }
  function next() { const id = queue.shift(); if (id) load(id); }
  next();
  function draw() {
    c.innerHTML = ""; svg = el("svg", {}, c);
    const W = c.clientWidth, H = c.clientHeight, pl = 40, pr = 24, pt = 20, pb = 46;
    const x = v => pl + (v - t0) / (t1 - t0) * (W - pl - pr), y = n => H - pb - n / Y * (H - pb - pt);
    const step = Y > 600 ? 100 : Y > 300 ? 50 : Y > 60 ? 20 : 10;
    for (let v = 0; v <= Y; v += step) {
      el("line", { x1: pl, x2: W - pr, y1: y(v), y2: y(v), stroke: "#2a2a3a" });
      el("text", { x: pl - 6, y: y(v) + 4, "text-anchor": "end", "font-size": 11, fill: "#9a9ab0" }).textContent = v;
    }
    const y0 = new Date(t0).getUTCFullYear(), y1 = new Date(t1).getUTCFullYear();
    const monthW = (W - pl - pr) / ((t1 - t0) / (30.44 * MS));
    for (let yr = y0; yr <= y1; yr++) for (let m = 0; m < 12; m++) {
      const v = Date.UTC(yr, m, 1); if (v < t0 || v > t1) continue;
      const px = x(v);
      if (m === 0) {
        el("line", { x1: px, x2: px, y1: pt, y2: H - pb + 10, stroke: "#3a3a52" });
        el("text", { x: px + 3, y: H - 6, "font-size": 12, "font-weight": 600, fill: "#c8c8d8" }).textContent = yr;
      } else {
        el("line", { x1: px, x2: px, y1: H - pb, y2: H - pb + 5, stroke: "#5a5a74" });
        if (monthW >= 8)
          el("text", { x: px, y: H - pb + 17, "text-anchor": "middle", "font-size": 10, fill: "#7a7a92" }).textContent = monthW >= 55 ? M[m] : monthW >= 26 ? M[m].slice(0, 3) : M[m][0].toUpperCase();
      }
    }
    let d = "M" + x(t0) + "," + y(0), prev = 0;
    for (const p of tr) { d += " L" + x(p.t) + "," + y(prev) + " L" + x(p.t) + "," + y(p.n); prev = p.n; }
    el("path", { class: "line", d });
    if (fc.length) {
      const a = { t: tr[tr.length - 1].t, m: N, lo: N, hi: N }, f = [a, ...fc];
      const up = f.map(q => x(q.t) + "," + y(q.hi)).join(" L"), dn = f.slice().reverse().map(q => x(q.t) + "," + y(q.lo)).join(" L");
      el("path", { class: "band", d: "M" + up + " L" + dn + " Z" });
      el("path", { class: "fc", d: "M" + f.map(q => x(q.t) + "," + y(q.m)).join(" L") });
    }
    const MONTHS = ["janvier","février","mars","avril","mai","juin","juillet","août","septembre","octobre","novembre","décembre"];
    const lastActual = new Date(tr[tr.length - 1].t), first = new Date(t0);
    const band = el("rect", { class: "hb", y: pt, height: H - pb - pt, width: 0 });
    const hit = el("rect", { x: pl, y: pt, width: W - pl - pr, height: H - pb - pt, fill: "transparent" });
    const ym = d => d.getUTCFullYear() * 12 + d.getUTCMonth();
    hit.addEventListener("mousemove", e => {
      const px = e.clientX - svg.getBoundingClientRect().left;
      const v = new Date(t0 + (px - pl) / (W - pl - pr) * (t1 - t0));
      const k = Math.min(Math.max(ym(v), ym(first)), ym(new Date(t1)));
      const y0 = Math.floor(k / 12), m0 = k % 12, start = Date.UTC(y0, m0, 1), end = Date.UTC(y0, m0 + 1, 1);
      band.setAttribute("x", Math.max(x(start), pl)); band.setAttribute("width", Math.min(x(end), W - pr) - Math.max(x(start), pl));
      let main, sub;
      if (k <= ym(lastActual)) {
        let n = 0; while (n < tr.length && tr[n].t < end) n++;
        main = n + " titres"; sub = "réel, fin " + MONTHS[m0] + " " + y0;
      } else {
        const f = fc.find(f => ym(new Date(f.t)) === k);
        main = "≈ " + Math.round(f.m) + " titres"; sub = "prévision, fin " + MONTHS[m0] + " " + y0 + " (" + Math.round(f.lo) + "–" + Math.round(f.hi) + ")";
      }
      cur = null; tip.innerHTML = "<b></b><small></small>"; tip.firstChild.textContent = main; tip.lastChild.textContent = sub;
      tip.style.display = "block";
      tip.style.left = Math.min(e.clientX + 14, innerWidth - tip.offsetWidth - 8) + "px"; tip.style.top = (e.clientY + 14) + "px";
    });
    hit.addEventListener("mouseleave", () => { band.setAttribute("width", 0); tip.style.display = "none"; });
    for (const p of pts.filter(p => p.a)) {
      const dot = el("circle", { class: "dot", cx: x(p.t), cy: y(p.n), r: 6 });
      dot.addEventListener("mouseenter", () => {
        cur = p; dot.setAttribute("r", 9);
        tip.innerHTML = "<b></b><small></small>"; tip.firstChild.textContent = p.title; tip.lastChild.textContent = p.d;
        const c = cover(p.id), slot = document.createElement("div"); slot.className = "ph"; tip.prepend(slot);
        const fill = c => { if (cur !== p) return; if (c.ok) { const im = c.img.cloneNode(); im.className = "cv"; slot.replaceWith(im); } else slot.remove(); };
        if (c.ok || c.failed) fill(c); else { c.cbs.push(fill); queue.splice(queue.indexOf(p.id) >>> 0, 1); load(p.id); }
        tip.style.display = "block";
      });
      dot.addEventListener("mousemove", e => { tip.style.left = Math.min(e.clientX + 14, innerWidth - tip.offsetWidth - 8) + "px"; tip.style.top = (e.clientY + 14) + "px"; });
      dot.addEventListener("mouseleave", () => { cur = null; dot.setAttribute("r", 6); tip.style.display = "none"; });
    }
  }
  draw(); addEventListener("resize", draw);
  </script></body></html>
  """

  defp build do
    data =
      @releases
      |> Enum.map(fn x -> [x["date"], x["title"], x["id"]] end)
      |> Jason.encode!()
      |> String.replace("</", "<\\/")

    @template
    |> String.replace("__DATA__", data)
    |> String.replace("__TRACKS__", Jason.encode!(@track_dates))
    |> String.replace("__FORECAST__", Jason.encode!(forecast()))
    |> String.replace("__TOTAL__", Integer.to_string(length(@track_dates)))
    |> String.replace("__ALBUMS__", Integer.to_string(length(@releases)))
    |> String.replace("__SINGLES__", Integer.to_string(@singles))
  end

  @horizon_months 24
  @z80 1.2816

  # Monthly new unique tracks -> Timestral-5M -> expected cumulative count with an approximate 80% band.
  # Per-month mean and variance come from the 21 quantiles (each weighted by the probability mass nearest to it);
  # the band assumes independent months.
  defp forecast do
    by_month = Enum.frequencies_by(@track_dates, &String.slice(&1, 0, 7))
    first = @track_dates |> hd() |> month_of()
    last = @track_dates |> List.last() |> month_of()

    series =
      first
      |> Stream.iterate(&next_month/1)
      |> Enum.take_while(&(&1 <= last))
      |> Enum.map(&(Map.get(by_month, month_key(&1), 0) * 1.0))

    levels = JulForecast.levels()
    weights = quantile_weights(levels)

    {rows, _} =
      series
      |> JulForecast.forecast(@horizon_months)
      |> Enum.map_reduce({length(@track_dates) * 1.0, 0.0, last}, fn qs, {cum, var, month} ->
        month = next_month(month)
        mean = weights |> Enum.zip(qs) |> Enum.sum_by(fn {w, q} -> w * q end)
        v = weights |> Enum.zip(qs) |> Enum.sum_by(fn {w, q} -> w * q * q end) |> Kernel.-(mean * mean) |> max(0.0)
        cum = cum + mean
        var = var + v
        sd = :math.sqrt(var)
        {y, m} = month
        date = y |> Date.new!(m, 1) |> Date.end_of_month() |> Date.to_iso8601()
        {[date, r1(cum), r1(max(cum - @z80 * sd, length(@track_dates) * 1.0)), r1(cum + @z80 * sd)], {cum, var, month}}
      end)

    rows
  end

  defp quantile_weights(levels) do
    padded = [0.0] ++ levels ++ [1.0]

    padded
    |> Enum.chunk_every(3, 1, :discard)
    |> Enum.map(fn [a, _, c] -> (c - a) / 2 end)
  end

  defp month_of(<<y::binary-size(4), "-", m::binary-size(2), _::binary>>), do: {String.to_integer(y), String.to_integer(m)}
  defp next_month({y, 12}), do: {y + 1, 1}
  defp next_month({y, m}), do: {y, m + 1}
  defp month_key({y, m}), do: "#{y}-#{String.pad_leading(Integer.to_string(m), 2, "0")}"
  defp r1(n), do: Float.round(n * 1.0, 1)

  defp page do
    case :persistent_term.get({__MODULE__, :page}, nil) do
      nil ->
        html = build()
        :persistent_term.put({__MODULE__, :page}, html)
        html

      html ->
        html
    end
  end

  @doc "Serves the Jul page, cached by clients for an hour."
  @spec index(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def index(conn, _params) do
    conn
    |> put_resp_content_type("text/html")
    |> put_resp_header("cache-control", "public, max-age=3600")
    |> send_resp(200, page())
  end
end
