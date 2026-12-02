defmodule AshGrpc.EndpointOptionsTest do
  use ExUnit.Case, async: false

  alias AshGrpc.TestSupport.CompressedEndpoint
  alias AshGrpc.TestSupport.Endpoint
  alias AshGrpc.TestSupport.HealthReflectionEndpoint
  alias AshGrpc.TestSupport.ReflectionEndpoint

  defp define(options) do
    Code.eval_string("""
    defmodule AshGrpc.EndpointOptionsTest.Endpoint#{System.unique_integer([:positive])} do
      use AshGrpc.Endpoint,
        domains: [AshGrpc.TestSupport.Blog],
        authenticator: AshGrpc.TestSupport.Authenticator,
        #{options}
    end
    """)
  end

  test "a misspelled option stops the build and names it" do
    assert_raise ArgumentError, ~r/helth/, fn -> define("helth: true") end
  end

  test "an option with a value of the wrong kind stops the build and names the option" do
    for {option, name} <- [
          {~s(health: "yes"), "health"},
          {~s(reflection: "yes"), "reflection"},
          {~s(response_meta: "yes"), "response_meta"},
          {~s(max_subscriptions: "ten"), "max_subscriptions"},
          {"max_subscriptions: 0", "max_subscriptions"},
          {"compressors: GRPC.Compressor.Gzip", "compressors"},
          {"compressors: [NotAModule]", "compressors"}
        ] do
      assert_raise ArgumentError, ~r/`#{name}:`/, fn -> define(option) end
    end
  end

  test "an option can be an expression the build works out" do
    {{:module, endpoint, _binary, _result}, _binding} =
      define("health: 1 + 1 == 2, max_subscriptions: 2 + 3")

    assert endpoint.__ash_grpc__(:max_subscriptions) == 5
    assert AshGrpc.Health.Server in endpoint.__meta__(:servers)
  end

  test "two endpoints start under one supervisor" do
    specs = [{Endpoint, port: 0}, {CompressedEndpoint, port: 0}]

    start_supervised!(%{
      id: :app,
      start: {Supervisor, :start_link, [specs, [strategy: :one_for_one]]}
    })
  end

  test "two endpoints with reflection start under one supervisor" do
    specs = [{ReflectionEndpoint, port: 0}, {HealthReflectionEndpoint, port: 0}]

    start_supervised!(%{
      id: :app,
      start: {Supervisor, :start_link, [specs, [strategy: :one_for_one]]}
    })
  end

  test "a port that is not an integer is refused, naming the port" do
    assert_raise ArgumentError, ~r/`port:`.*"50051"/, fn -> Endpoint.child_spec(port: "50051") end
    assert_raise ArgumentError, ~r/`port:`/, fn -> Endpoint.child_spec([]) end
  end
end
