# Points the running dev node at the fake Spotify, and fills the backlog of one user made for it.
# PW_NODE=dev_<name>@<host> elixir --sname setup$$ setup.exs <scenario> [user] [port]
[scenario | rest] = System.argv()
user = Enum.at(rest, 0, "backlog_e2e")
port = Enum.at(rest, 1, "4779")
unless String.starts_with?(user, "backlog_e2e"), do: raise("only for the users backlog_e2e*")
host = :net_adm.localhost() |> to_string() |> String.split(".") |> hd()
node = String.to_atom(System.get_env("PW_NODE") || "dev@#{host}")
unless Node.connect(node), do: raise("cannot reach #{node}")

run = fn code, binding ->
  case :rpc.call(node, Code, :eval_string, [code, binding], 60_000) do
    {:badrpc, reason} -> raise(inspect(reason, limit: 30, printable_limit: 500))
    {result, _binding} -> result
  end
end

code = File.read!(Path.join(__DIR__, "scenario.exs"))
IO.puts(run.(code, scenario: scenario, name: user, port: port, albums: File.read!(Path.join(__DIR__, "albums.json"))))
