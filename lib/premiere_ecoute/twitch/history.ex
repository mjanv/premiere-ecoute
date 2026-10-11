defmodule PremiereEcoute.Twitch.History do
  @moduledoc false

  @type t() :: %__MODULE__{
          username: String.t(),
          user_id: String.t(),
          request_id: String.t(),
          start_time: DateTime.t(),
          end_time: DateTime.t()
        }

  defstruct [:username, :user_id, :request_id, :start_time, :end_time]

  alias PremiereEcouteCore.Zipfile

  @uuid ~r/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/

  @doc "Maximum accepted size of an uploaded Twitch export, in bytes."
  @spec max_file_size() :: pos_integer()
  def max_file_size, do: 100_000_000

  @doc "Returns true when the given value is a server-generated history id (lowercase UUID)."
  @spec valid_id?(term()) :: boolean()
  def valid_id?(id) when is_binary(id), do: Regex.match?(@uuid, id)
  def valid_id?(_id), do: false

  @doc """
  Returns the absolute path of a user's stored history file.

  Files live under the owner's directory, so a user can only address their own files. Raises on an id that is not a server-generated UUID.
  """
  @spec file_path(integer(), String.t()) :: String.t()
  def file_path(user_id, id) when is_integer(user_id) do
    unless valid_id?(id), do: raise(ArgumentError, "invalid history id")
    Path.join([user_dir(user_id), "#{id}.zip"])
  end

  @doc "Returns true when the user owns a stored history with this id."
  @spec exists?(integer(), term()) :: boolean()
  def exists?(user_id, id), do: valid_id?(id) and File.exists?(file_path(user_id, id))

  @doc """
  Stores an uploaded zip for a user under a server-generated UUID and returns that id.

  The name never derives from the archive content.
  """
  @spec store(integer(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def store(user_id, source) when is_integer(user_id) do
    id = Ecto.UUID.generate()

    with :ok <- File.mkdir_p(user_dir(user_id)),
         :ok <- File.cp(source, file_path(user_id, id)) do
      {:ok, id}
    end
  end

  @doc "Deletes stored histories last modified before the given datetime. Returns the number of deleted files."
  @spec delete_before(DateTime.t()) :: non_neg_integer()
  def delete_before(%DateTime{} = datetime) do
    cutoff = DateTime.to_unix(datetime)

    [root_dir(), "*", "*.zip"]
    |> Path.join()
    |> Path.wildcard()
    |> Enum.filter(fn path ->
      case File.stat(path, time: :posix) do
        {:ok, %{mtime: mtime}} -> mtime < cutoff
        _ -> false
      end
    end)
    |> Enum.count(&(File.rm(&1) == :ok))
  end

  defp root_dir, do: Path.join(PremiereEcoute.uploads_dir(), "twitch_history")
  defp user_dir(user_id), do: Path.join(root_dir(), Integer.to_string(user_id))

  @doc "Reads and parses a Twitch history from a zip file."
  @spec read(String.t()) :: t() | nil
  def read(file) do
    file
    |> Zipfile.json("request/metadata.json")
    |> case do
      %{
        "Username" => username,
        "UserID" => user_id,
        "RequestID" => request_id,
        "StartTime" => start_time,
        "EndTime" => end_time
      } ->
        %__MODULE__{
          username: username,
          user_id: user_id,
          request_id: request_id,
          start_time: Timex.parse!(start_time, "{ISO:Extended:Z}"),
          end_time: Timex.parse!(end_time, "{ISO:Extended:Z}")
        }

      _ ->
        nil
    end
  end
end
