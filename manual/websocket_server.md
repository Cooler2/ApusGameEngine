# WebSocket server

A WebSocket is a long-lived, two-way message channel that starts as an ordinary HTTP request.
In Apus it is part of `THttpServer` (unit `Apus.HttpServer`): one server answers HTTP
requests and holds WebSocket connections on the same port. The protocol itself (RFC 6455:
handshake, frames, close handshake, keepalive) is in `Apus.WebSocket` and works without
sockets; `THttpServer` connects it to `Apus.TCP`.

Use it when the server has to push data to a client without waiting for a request: game
state, chat, notifications. For plain request/response, ordinary HTTP (or a deferred
long-poll, `ctx.Defer`) is enough.

Status: server side only. There is no client transport in the engine yet (see
[Client side](#client-side)), and no TLS: `wss://` is terminated by a reverse proxy.

## Quick start

```pascal
uses Apus.Core, Apus.Types, Apus.HttpServer, Apus.WebSocket;

type
  TGameServer=class
    http:THttpServer;
    procedure OnRequest(ctx:THttpContext);
    procedure OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
    procedure OnWsClose(handle:THttpReqHandle;code:word;const reason:String8);
  end;

procedure TGameServer.OnRequest(ctx:THttpContext);
begin
  if ctx.uri='ws' then begin
    if not SessionValid(ctx.Cookie('session')) then begin
      ctx.RespondError('403 Forbidden');
      exit;
    end;
    if ctx.AcceptWebSocket then
      AddPlayer(ctx.Handle); // the handle identifies this connection from now on
  end else
    ctx.RespondError('404 Not Found');
end;

procedure TGameServer.OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
begin
  // msg.opcode is Text or Binary; msg.data is the payload, msg.Text copies it as a string
  http.WsSendText(handle,'echo:'+msg.Text);
end;

procedure TGameServer.OnWsClose(handle:THttpReqHandle;code:word;const reason:String8);
begin
  RemovePlayer(handle); // called exactly once per accepted WebSocket
end;

// setup
http:=THttpServer.Create(8080);    // localhost only; see "Behind a reverse proxy"
http.onRequest:=OnRequest;
http.onWsMessage:=OnWsMessage;
http.onWsClose:=OnWsClose;
// main loop
repeat
  http.Poll;   // accepts, reads, delivers messages, sends keepalive pings
  Sleep(1);
until done;
```

All handlers run inside `Poll`, on the thread that calls it. Like the rest of the HTTP
server this is single-threaded: call `Poll`, `WsSend` and the other methods from that one
thread.

## The handle

`ctx.Handle` is the same value before and after `AcceptWebSocket`, and it stays valid until
`onWsClose` returns. Use it as the key of your player/connection record. After the
connection is gone, every `Ws*` call with that handle is silently ignored and
`server.IsAlive(handle)` is false - a stale handle can't reach a new connection in the
same slot.

## Authorization

Decide whether a peer may have a WebSocket **before** accepting it, in `onRequest`. Two
patterns are supported.

### 1. Authorize the upgrade request (recommended)

The upgrade request is an ordinary HTTP request: check credentials there and answer with
`AcceptWebSocket` or `RespondError('403 Forbidden')`. A browser's `new WebSocket(url)`
can't add headers, so the credentials come as:

- **a session cookie** (`ctx.Cookie('session')`) - sent by the browser automatically for
  the same site;
- **a token in the query** (`ctx.Param('token')`) - for native clients and cross-site
  pages. Query strings end up in proxy and server logs, so don't put a long-lived password
  or session id there: issue a short-lived, one-time ticket through an authenticated HTTP
  request first and accept it once.

Unauthorized peers never get past HTTP: they never hold a WebSocket, so they cost only one
request (and the IP penalty of `requestPenalty`).

**Check `Origin` when you authorize by cookie.** The browser attaches your cookie also when a
page of *another* site opens a WebSocket to your server (cross-site WebSocket hijacking): the
attacker's script then talks to your server as the logged-in user. Browsers always send the
page's origin in the `Origin` header, so refuse foreign ones:

```pascal
origin:=ctx.Header('Origin');
if (origin<>'') and (origin<>'https://game.example.com') then begin
  ctx.RespondError('403 Forbidden');
  exit;
end;
```

An empty `Origin` can be allowed: it comes from native clients, which don't have the user's
cookie anyway. With a one-time ticket in the query the check is not needed (another site
can't know the ticket), but it doesn't hurt.

### 2. Authorize by the first message

When the credentials must travel inside the WebSocket (a login message), accept with a
tiny message limit and raise it once the peer has proved who it is:

```pascal
// onRequest
if ctx.uri='ws-login' then
  if ctx.AcceptWebSocket('',256) then       // up to 256-byte messages until login
    http.WsSetDeadline(ctx.Handle,5000);    // and 5 seconds to log in

// onWsMessage
if not IsLoggedIn(handle) then begin
  if CheckLogin(msg.Text) then begin
    SetLoggedIn(handle);
    http.WsSetDeadline(handle,0);                     // cancel the deadline
    http.WebSocket(handle).maxMessageSize:=64*1024;   // the normal limit
  end else
    http.WsClose(handle,WS_CLOSE_POLICY,'Login failed');
  exit;
end;
```

Until login a peer can only send small messages; a bigger one closes the connection with
1009. Always set the deadline: without it an idle unauthenticated socket stays open for as
long as it answers pings. A peer that hasn't logged in by then is closed with 1008
"Timeout" (`onWsClose` follows as usual). `WsSetDeadline` is a general per-connection
timer: set it again to move it, 0 cancels it.

This works however TCP groups the bytes, because `onWsMessage` gets one message at a time:
- the next message is parsed only after the handler returns, so a limit raised by the login
  handler already applies to a message that came in the same packet;
- the deadline is checked when data arrives, before anything is delivered: a login that
  comes too late is not delivered and can't cancel the closing;
- after `WsClose` (and the deadline's close) the peer's data messages are dropped, as in
  browsers: nothing reaches the handler after you decided to close.

## Limits and memory

A WebSocket server must survive hostile clients. Memory per connection is bounded:

| What grows | Bound | When exceeded |
|---|---|---|
| A frame still arriving (TCP buffer) | `maxMessageSize` + 14 bytes | a frame declaring more fails on its header: close 1009 |
| A fragmented message being assembled | `maxMessageSize` | close 1009 |
| Received messages not yet delivered | `maxQueuedBytes` (payload + 64 bytes each); with `onWsMessage` at most one | close 1008 |
| Unsent output (the peer doesn't read) | `server.wsMaxSendQueue` | connection dropped, `onWsClose` with 1006 "Send queue overflow" |
| Pong answers to a Ping flood | one Pong per read | - |

Settings:

- `server.wsMaxMessageSize` - default limit for accepted WebSockets, 64 KB. Per connection:
  the `maxMessageSize` argument of `AcceptWebSocket`, or later
  `server.WebSocket(handle).maxMessageSize`. Setting it also resets the session's
  `maxQueuedBytes` to its default, 4 × (maxMessageSize + 64); set `maxQueuedBytes` after it
  if you need another value.
- `server.wsMaxSendQueue` - 1 MB by default. Raise it if you send big snapshots to slow
  clients; it is the price of one slow client.
- `server.maxConnections` and the IP penalty (`banThreshold`, `PenalizeIP`) apply to
  WebSockets too: a WebSocket counts as a connection. Call
  `PenalizeIP(server.RemoteIP(handle),weight)` yourself for abuse you detect at the message
  level (bad login, malformed game commands).

Pick `maxMessageSize` from your protocol, not "big enough for everything": a game command
is usually well under 1 KB, and the limit is also the amount of memory one hostile client
can hold per connection several times over.

## Sending

- `WsSendText(handle,text)` - a Text message; the text must be valid UTF-8 (checked by
  ASSERT; the browser closes the connection on invalid UTF-8).
- `WsSend(handle,data)` / `WsSend(handle,ptr,size)` - a Binary message. Prefer Binary for
  a game protocol, Text for JSON.
- Data goes to the socket immediately, also when called outside `Poll`.
- **Throttle** on `WsPendingBytes(handle)`: bytes produced but not yet accepted by the
  socket. For state updates, skip or merge an update while the client still has a backlog
  (e.g. > 64 KB pending) instead of queuing more - a slow client then gets fewer updates
  instead of being dropped by `wsMaxSendQueue`.
- Each message is sent as one frame. There is no compression (permessage-deflate is not
  negotiated).

## Keepalive and closing

- **Keepalive.** After `server.wsPingInterval` ms of silence (default 30000, 0 = off) the
  server sends a Ping; a peer that sends nothing within the session's `pongTimeout`
  (15000 ms) is dropped with 1006 "No answer to Ping". Browsers and the engine's session
  answer pings automatically. Tune per connection via `server.WebSocket(handle)`
  (`pingInterval`, `pongTimeout`, `closeTimeout`). The HTTP `keepAliveTimeout` does not
  apply to WebSockets.
- **Closing.** `WsClose(handle,code,reason)` starts the close handshake: the peer answers,
  then `onWsClose` comes with the code. A peer that doesn't answer within `closeTimeout`
  (5000 ms) is dropped. Use codes 1000 (normal), 1001 (going away), 1008 (policy), 1011
  (internal error) or your own 4000-4999; a reserved code is a programmer error (ASSERT,
  replaced by 1011 in release).
- `server.Close(handle)` drops the TCP connection without a close handshake - for abusers.
- **`onWsClose`** comes exactly once per accepted WebSocket, whatever ended it: close
  handshake, protocol error (1002, 1007), limits (1008, 1009), timeouts or a lost
  connection (1006). The code and reason are those of the side that ended it: the client's
  when the client started the close handshake, yours (the `WsClose` arguments, e.g.
  1008 "Timeout" for a deadline) when the server did. Messages that arrived before the
  close are delivered first; data messages that arrive after your `WsClose` are dropped.
  The handle is still valid inside the handler.
- **Server shutdown.** Freeing `THttpServer` sends 1001 Going Away to every WebSocket
  (best effort) and does **not** call `onWsClose`: clean up your own records yourself.

## Polled receive

If `onWsMessage` is not assigned, messages wait in the session's queue and you take them
when convenient:

```pascal
ws:=http.WebSocket(handle);
while (ws<>nil) and ws.Receive(msg) do HandleMessage(handle,msg);
```

The queue is bounded by `maxQueuedBytes` (overflow closes with 1008), and messages still
queued when the connection ends are dropped. The event is simpler; polling suits code
that processes each player at its own pace (e.g. once per game tick).

## Behind a reverse proxy

`THttpServer.Create(port)` listens on localhost only. In production put it behind nginx
(or another proxy) that terminates TLS (`wss://`) and forwards the upgrade:

```nginx
location /ws {
    proxy_pass http://127.0.0.1:8080;
    proxy_http_version 1.1;                 # the upgrade needs HTTP/1.1
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_read_timeout 120s;                # longer than wsPingInterval
}
```

- `proxy_read_timeout` must exceed `wsPingInterval` (and the client's own ping interval),
  or the proxy cuts quiet connections.
- Set `server.realIPHeader:='X-Real-IP'`. Without it `ctx.remoteIP` is the proxy's address,
  and the per-IP penalty and ban hit all clients together. With it, on connections from a
  loopback address the server takes the client address from that header: `ctx.remoteIP`,
  `RemoteIP(handle)`, the penalty and GeoIP use it, and a banned client gets
  `429 Too Many Requests`. The proxy must **set** the header (`proxy_set_header`, as above),
  replacing whatever the client sent; don't use an appended list like `X-Forwarded-For`.
  The header is trusted only from loopback, so a proxy on another machine isn't supported
  yet. The proxy's own connections are never refused for a penalty: its address is shared by
  all its clients, each of them is judged by its own address per request.
- **IPv6 clients.** The address API is IPv4-only, so an IPv6 client address in the header
  becomes a pseudo address in `240.0.0.0/4` (a reserved range, never a real client): a hash
  of the client's /64 network, the block one subscriber usually gets. Penalties and bans
  work per /64; GeoIP knows nothing about these addresses; logs show them as `24x.x.x.x`.
  `::ffff:a.b.c.d` (IPv4-mapped, from a dual-stack listener) is taken as the IPv4 address.
  For finer limits on IPv6 traffic use the proxy (`limit_req`/`limit_conn` in nginx).
- Use `bindAll=true` only when the server faces the network directly (no TLS then: only
  `ws://`, acceptable for LAN or debugging).

## Client side

A native client is `TWsClient` from `Apus.WSClient`: `ws://` only (no TLS, so no `wss://`),
single-threaded, driven by `Poll` like the server:

```pascal
client:=TWsClient.Create;
client.onOpen:=OnOpen;          // the handshake is done: start talking
client.onMessage:=OnMessage;    // one call per message, as on the server
client.onClose:=OnClose;        // once per Connect, whatever ended it
client.Connect('ws://127.0.0.1:8080/ws?ticket='+ticket,'game.v1');
...
client.Poll;                    // every frame: I/O, keepalive, timeouts, then the events
...
procedure TGame.OnMessage(client:TWsClient;const msg:TWsMessage);
var buf:TBuffer;
begin
  buf:=msg.AsBuffer;            // binary: read like any TBuffer; Text: msg.Text
  ...
end;
```

- **Sending:** `Send` (bytes, `ByteArray` or a `TWriteBuffer`) and `SendText` work while
  `state=Open`, otherwise they are ignored; `PendingBytes` tells how much hasn't gone out.
- **Failures** come as `onClose` with 1006 and a reason: refused connection, timeout
  (`connectTimeout`, 10 s for TCP and the handshake together), lost connection, refused
  upgrade. `httpStatus` tells a refusal from a network problem: 403 means "log in again",
  0 means no answer. A malformed URL or `wss://` raises `EError` in `Connect` at once.
- **Reconnect:** call `Connect` again once `Closed`, also right from `onClose`. Add a delay
  (and back off) in real code rather than reconnecting in a loop.
- **One message at a time**, as on the server: with `onMessage` the next message is parsed
  only after the handler has returned, so what the handler does (raise
  `Session.maxMessageSize` after a login, answer, `Close`) applies to the very next message,
  however TCP grouped them. After `Close` no more messages are delivered.
- **Polled mode:** without `onMessage` take messages with `client.Receive(msg)`.
- **Limits:** the client trusts its server more than the server trusts clients:
  `maxMessageSize` is 16 MB by default. Ping every `pingInterval` (30 s).
- A host name is resolved inside `Connect` and blocks for the DNS lookup; pass an IP
  address, or connect from a thread that may block, where that matters.

Connecting to a `wss://` server needs TLS, which the engine doesn't have yet.

A browser client is the standard `WebSocket` API:

```js
const ws=new WebSocket('wss://example.com/ws?ticket='+ticket,'game.v1');
ws.binaryType='arraybuffer';
ws.onmessage=e=>handle(e.data);
```

The second argument offers subprotocols; the server selects one with
`ctx.AcceptWebSocket('game.v1')`. It must be one of the offered, see
`ctx.Header('Sec-WebSocket-Protocol')` (a repeated header gives all its values joined with
`, `): selecting another one is a programmer error, answered with 500 and logged, since the
client would have to fail the connection anyway. Use a subprotocol name to version your
protocol.

## Checking interoperability

`tools/WsEcho` is an echo server on `THttpServer` (and an echo client on `TWsClient`):

- **Browser:** run `WsEcho -ping 1000` and open `http://127.0.0.1:9001/`. The page
  (`tools/WsEcho/echo.html`) tests the browser's `WebSocket` against the server: UTF-8 text,
  binary, all length encodings, 16 MB messages, order, server pings, close codes, a
  subprotocol, the message limit, a refused upgrade. It also has a box for manual messages.
  Open it through your proxy to check the proxy configuration as well.
- **Autobahn TestSuite** (the standard conformance suite, needs Docker):
  `tools/WsEcho/autobahn/server.sh` and `client.sh`.

## Known limitations

- No TLS, no permessage-deflate, no client transport (see above).
- IPv4 only (`Apus.TCP`).

## Logging

Connections, disconnections and network errors are logged at Info level and above;
individual transfers are not. To debug the traffic, set `tcpLogTraffic:=true`
(`Apus.TCP`) and the log verbosity to Debug: every `recv`/`send` is then logged with its
size and the first bytes in hex. Don't leave it on in production: a busy WebSocket fills
the log quickly.

## Reference

- `Apus.HttpServer`: `THttpContext.IsWebSocket`, `AcceptWebSocket`; `THttpServer.onWsMessage`,
  `onWsClose`, `WsSend`, `WsSendText`, `WsClose`, `WsSetDeadline`, `WebSocket`,
  `WsPendingBytes`, `RemoteIP`, `wsMaxMessageSize`, `wsMaxSendQueue`, `wsPingInterval`,
  `realIPHeader`.
- `Apus.WebSocket`: `TWsSession` (limits, keepalive, state, `Receive`), `TWsMessage`,
  `WS_CLOSE_*` codes, handshake functions for a client.
- Tests: `Base/tests/TestHttpServer.dpr` (server with a client over TCP),
  `Base/tests/TestWebSocket.dpr` (protocol and session without sockets).
