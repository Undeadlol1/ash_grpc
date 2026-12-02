defmodule AshGrpc.TestSupport.HealthSafeInterceptor do
  @moduledoc false
  # Written like the example in documentation/topics/interceptors-and-response-meta.md
  @behaviour GRPC.Server.Interceptor

  @impl true
  def init(opts), do: opts

  @impl true
  def call(request, stream, next, _opts) do
    case AshGrpc.Authenticator.fetch_opts(stream) do
      {:ok, _ash_opts} -> next.(request, stream)
      :error -> next.(request, stream)
    end
  end
end
