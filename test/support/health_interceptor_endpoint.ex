defmodule AshGrpc.TestSupport.HealthInterceptorEndpoint do
  @moduledoc false
  use AshGrpc.Endpoint,
    domains: [AshGrpc.TestSupport.Blog],
    authenticator: AshGrpc.TestSupport.Authenticator,
    interceptors: [AshGrpc.TestSupport.HealthSafeInterceptor],
    health: true
end
