# Running in production

The endpoint speaks plain HTTP/2 (h2c) unless you give it a certificate (see
[TLS](endpoint-options.md#tls)). Usually you run it behind a proxy that terminates TLS, on a
port the proxy reaches and nothing else does.

    children = [{MyAppWeb.GrpcEndpoint, port: 50051}]

Do not publish that port on the host. Browsers and native gRPC clients both
arrive over the proxy's HTTPS port.

## Routing with nginx

One hostname can serve your web app and gRPC. Route on `Content-Type`, not on
the path, since gRPC paths are `/package.Service/Method`. A browser's CORS
preflight has no `Content-Type`, only the headers it announces, so
`x-grpc-web` stands in for it.

    upstream grpc_upstream {
        server app:50051;
        keepalive 32;
    }

    upstream grpc_web_upstream {
        server app:50051;
        keepalive 32;
    }

    map "$request_method $content_type $http_access_control_request_headers" $api_protocol {
        default "";
        "~*^\S+ application/grpc-web" "grpc_web";
        "~*^\S+ application/grpc" "grpc";
        "~*^OPTIONS  .*x-grpc-web" "grpc_web";
    }

    server {
        listen 443 ssl;
        http2 on;

        error_page 418 = @grpc;
        error_page 419 = @grpc_web;

        location / {
            if ($api_protocol = grpc) { return 418; }
            if ($api_protocol = grpc_web) { return 419; }
            proxy_pass http://web_app;
        }

        location @grpc {
            client_max_body_size 0;
            grpc_pass grpc://grpc_upstream;
            grpc_send_timeout 1h;
            grpc_read_timeout 1h;
        }

        location @grpc_web {
            client_max_body_size 0;
            proxy_pass http://grpc_web_upstream;
            proxy_http_version 1.1;
            proxy_buffering off;
            proxy_set_header Connection "";
            proxy_send_timeout 1h;
            proxy_read_timeout 1h;
        }
    }

  * `return` plus `error_page ... = @name` is the safe way to pick a location by
    variable: the original URI reaches the named location untouched.
  * Keep two upstream blocks. An upstream's keepalive pool is shared by every
    request through it, and a pooled HTTP/1.1 connection handed to `grpc_pass`
    fails with `no connection data found for keepalive http2`.
  * The gRPC-Web location uses HTTP/1.1: the server answers gRPC-Web itself,
    so no translation is needed.
  * Client-streaming and two-way calls pass through `grpc_pass` message by
    message; no extra setting is needed.

## Long-lived streams

A subscription or server stream stays open as long as the client listens. The
default 60 second proxy timeouts cut it. Raise the read and send timeouts on
both locations to the longest stream you accept (`1h` above), and have clients
reconnect when a stream ends.

One connection carries at most 100 streams at once. A client that opens more
subscriptions than that on one connection has the rest wait, so it needs a
second connection.

Every open subscription re-reads its whole list on each write to its
resource, so cap them with the endpoint's `max_subscriptions` option (default
`1000` per node; one more is answered `RESOURCE_EXHAUSTED`). Set it to what
your database can serve at your write rate.

## A CDN in front

A CDN or an HTTP reverse proxy in front of nginx must pass gRPC through. On
Cloudflare that is a zone setting (Network, gRPC) and it needs HTTP/2 to the
origin. Without it, native gRPC calls fail before they reach your proxy, while
gRPC-Web, which is ordinary HTTP, keeps working.

## Health checks

Turn the health service on (`health: true`, see [Health checks](endpoint-options.md#health-checks)) so
a probe can ask the listener itself. From a container with `curl` and HTTP/2:

    printf '\0\0\0\0\0' | curl -sS --http2-prior-knowledge -X POST \
      -H 'content-type: application/grpc' -H 'te: trailers' --data-binary @- \
      -D - -o /dev/null http://localhost:50051/grpc.health.v1.Health/Check \
      | grep -qi '^grpc-status: 0'

The five zero bytes are an empty request message. Without a message the
server answers HTTP `200` with `grpc-status: 12`, so a probe that checks only
the HTTP status passes without asking the health service anything. The command
above exits `0` only when the trailer says `grpc-status: 0`. Any other status,
a `404` (health is off, or the listener is not this endpoint) or no answer
makes it exit non-zero. `grpc_health_probe` or `grpcurl` do the same check
with less typing.

## Zero-downtime releases

If the proxy points at one of two app containers during a release, flip the
gRPC upstream together with the HTTP one, and read both back before reloading.
Streams open on the old container end when it stops, so clients reconnect.

When the app stops, it takes no new calls and gives the calls in flight 5
seconds to finish. One that takes longer, and every open stream, ends with
`UNAVAILABLE`.
