defmodule PremiereEcouteWeb.JulForecast do
  @moduledoc """
  Embedded Timestral-5M forecaster (ONNX through Ortex) for the `/jul` page.

  The ONNX graph only contains the network (patch embedding, transformer, quantile head), with a fixed context
  of 512 steps and a horizon of 32 steps. Normalization, masks and de-normalization live outside of it and are
  ported here from the reference implementation shipped with the export
  (`onnx-community/Timestral-5M-ONNX`, `reference/prep.ts`), itself a port of upstream `mistralai/timestral`.

  Model weights: Timestral-5M, Mistral AI, modified MIT license (`priv/models/timestral-LICENSE.txt`).
  """

  @patch 32
  @ctx 512
  @np 16
  @tokens 17
  @horizon 32
  @min_scale 1.0e-6
  @eps32 1.1920928955078125e-7
  @cap_k 1.0e4

  @levels [0.01, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.55, 0.6, 0.65, 0.7, 0.75, 0.8, 0.85, 0.9, 0.95, 0.99]

  @model_path Path.join([__DIR__, "..", "..", "..", "priv", "models", "timestral-5m.onnx"]) |> Path.expand()

  @doc "Quantile levels of each forecast step."
  def levels, do: @levels

  @doc """
  Forecasts the next `steps` (max #{@horizon}) values of a regular series.

  Returns, for each step, the 21 quantiles (levels from `levels/0`) as a list of floats.
  """
  @spec forecast([number()], pos_integer()) :: [[float()]]
  def forecast(series, steps) when steps in 1..@horizon//1 do
    prep = prepare(series)

    preds =
      @model_path
      |> Ortex.load()
      |> Ortex.run({
        Nx.tensor(prep.scaled, type: :f32),
        Nx.tensor(prep.missing, type: :f32),
        Nx.tensor(prep.time_mask, type: :u8),
        Nx.tensor(prep.variate_mask, type: :u8),
        Nx.tensor(prep.positions, type: :s64)
      })
      |> elem(0)
      |> Nx.backend_transfer(Nx.BinaryBackend)
      |> Nx.to_list()

    preds |> finish(prep) |> Enum.take(steps)
  end

  # --- pre-processing ---------------------------------------------------------------------------------------

  defp f32(x) do
    <<v::float-32>> = <<x::float-32>>
    v
  end

  defp prepare(series) do
    n = min(length(series), @ctx)
    padded = List.duplicate(nil, @ctx - n) ++ Enum.take(series, -n)
    obs = Enum.map(padded, &(&1 != nil))

    rows =
      for sign <- [1.0, -1.0] do
        Enum.map(padded, fn
          nil -> 0.0
          v -> sign * f32(v)
        end)
      end

    scaled_rows = Enum.map(rows, &scale_row(&1, obs))
    observed = for {v, true} <- Enum.zip(hd(rows), obs), do: v

    obs_patch = obs |> Enum.chunk_every(@patch) |> Enum.map(&Enum.any?/1)
    {key_valid, _} = Enum.map_reduce(obs_patch, false, fn o, started -> {started or o, started or o} end)
    first_obs = Enum.find_index(obs_patch, & &1) || 0

    time_mask =
      for _r <- 1..2 do
        [
          for q <- 0..(@tokens - 1) do
            for k <- 0..(@tokens - 1) do
              mask_value(q, k, key_valid)
            end
          end
        ]
      end

    %{
      scaled: Enum.map(scaled_rows, & &1.scaled),
      missing: for(_ <- 1..2, do: Enum.map(obs, &if(&1, do: 0.0, else: 1.0))),
      time_mask: time_mask,
      variate_mask: for(s <- 0..(@tokens - 1), do: for(_ <- [s], do: [[1, 0], [0, 1]])),
      positions: for(_ <- 1..2, do: Enum.map(0..(@tokens - 1), &(&1 - first_obs))),
      loc: Enum.map(scaled_rows, & &1.loc),
      scale: Enum.map(scaled_rows, & &1.scale),
      ctx_min: Enum.map(rows, fn row -> row |> observed_of(obs) |> Enum.min(fn -> 0.0 end) end),
      ctx_max: Enum.map(rows, fn row -> row |> observed_of(obs) |> Enum.max(fn -> 0.0 end) end),
      nonnegative: observed != [] and Enum.all?(observed, &(&1 >= 0))
    }
  end

  defp observed_of(row, obs), do: for({v, true} <- Enum.zip(row, obs), do: v)

  defp mask_value(q, k, key_valid) do
    kv = fn i -> Enum.at(key_valid, i) end

    cond do
      q < @np and k < @np -> if((k <= q and kv.(k)) or q == k, do: 1, else: 0)
      q < @np -> 0
      k < @np -> if(kv.(k), do: 1, else: 0)
      true -> 1
    end
  end

  # Causal per-patch statistics (Welford, float64) then asinh((x - loc) / scale).
  defp scale_row(x, obs) do
    {stats, _} =
      Enum.zip(x, obs)
      |> Enum.map_reduce({0.0, 0.0, 0.0, 0.0}, fn {v, o}, {cum_w, cum_x, m2, prev} ->
        {w, v} = if o, do: {1.0, v}, else: {0.0, 0.0}
        cum_w = cum_w + w
        cum_x = cum_x + w * v
        den = max(cum_w, 1.0)
        mean = cum_x / den
        m2 = m2 + (v - prev) * (v - mean) * w
        variance = m2 / max(den - 1.0, 1.0)
        out = {f32(mean), f32(max(:math.sqrt(variance), @min_scale))}
        {out, {cum_w, cum_x, m2, mean}}
      end)

    stats_t = List.to_tuple(stats)

    scaled =
      x
      |> Enum.zip(obs)
      |> Enum.with_index()
      |> Enum.map(fn {{v, o}, t} ->
        {loc, sc} = elem(stats_t, div(t, @patch) * @patch + @patch - 1)
        sc = max(sc, @eps32)
        if o, do: f32(:math.asinh(f32(f32(f32(v) - loc) / sc))), else: 0.0
      end)

    {loc, scale} = elem(stats_t, @ctx - 1)
    %{scaled: scaled, loc: loc, scale: scale}
  end

  # --- post-processing --------------------------------------------------------------------------------------

  defp finish(preds, prep) do
    # preds: [2, horizon, nq]
    rows =
      for {row, r} <- Enum.with_index(preds) do
        scale = Enum.at(prep.scale, r)
        loc = Enum.at(prep.loc, r)
        cap = scale * @cap_k
        lo = Enum.at(prep.ctx_min, r) - cap
        hi = Enum.at(prep.ctx_max, r) + cap

        Enum.map(row, fn qs ->
          qs
          |> Enum.map(fn z -> f32(f32(:math.sinh(z)) * scale + loc) end)
          |> Enum.map(&(&1 |> max(lo) |> min(hi)))
        end)
      end

    [r0, r1] = rows

    for {a, b} <- Enum.zip(r0, r1) do
      b_flipped = Enum.reverse(b)

      for {x, y} <- Enum.zip(a, b_flipped) do
        v = 0.5 * (x + -y)
        if prep.nonnegative, do: max(v, 0.0), else: v
      end
    end
  end
end
