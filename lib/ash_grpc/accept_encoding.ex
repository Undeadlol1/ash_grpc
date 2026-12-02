defmodule AshGrpc.AcceptEncoding do
  @moduledoc false
  # grpc_server 1.1.0 splits `grpc-accept-encoding` on "," and keeps the spaces,
  # so a client that sends "identity, deflate, gzip" (Python, C++, Ruby) is told
  # it does not accept gzip. This Cowboy middleware takes the spaces out first.
  # Delete it when grpc_server trims the list itself.
  @behaviour :cowboy_middleware

  @header "grpc-accept-encoding"

  @doc false
  def middlewares, do: [__MODULE__, :cowboy_router, :cowboy_handler]

  @impl true
  def execute(%{headers: %{@header => accepted} = headers} = req, env),
    do: {:ok, %{req | headers: %{headers | @header => String.replace(accepted, " ", "")}}, env}

  def execute(req, env), do: {:ok, req, env}
end
