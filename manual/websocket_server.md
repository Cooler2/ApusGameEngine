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

### 2. Authorize by the first message

When the credentials must travel inside the WebSocket (a login message), accept with a
tiny message limit and raise it once the peer has proved who it is:

```pascal
// onRequest
if ctx.uri='ws-login' then
  ctx.AcceptWebSocket('',256);  // up to 256-byte messages until login

// onWsMessage
if not IsLoggedIn(handle) then begin
  if CheckLogin(msg.Text) then begin
    SetLoggedIn(handle);
    http.WebSocket(handle).maxMessageSize:=64*1024; // the normal limit
  end else
    http.WsClose(handle,WS_CLOSE_POLICY,'Login failed');
  exit;
end;
```

Until login a peer can only send small messages; a bigger one closes the connection with
1009. The server has no built-in login timeout: keep the accept time per handle and close
connections that haven't logged in within a few seconds (`WsClose(handle,WS_CLOSE_POLICY)`
from your periodic code), otherwise an idle unauthenticated socket stays open for as long
as it answers pings.

## Limits and memory

A WebSocket server must survive hostile clients. Memory per connection is bounded:

| What grows | Bound | When exceeded |
|---|---|---|
| A frame still arriving (TCP buffer) | `maxMessageSize` + 14 bytes | a frame declaring more fails on its header: close 1009 |
| A fragmented message being assembled | `maxMessageSize` | close 1009 |
| Received messages not yet delivered | `maxQueuedBytes` (payload + 64 bytes each) | close 1008 |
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
  WebSockets too: a WebSocket counts as a connection. Call `PenalizeIP` yourself for abuse
  you detect at the message level (bad login, malformed game commands).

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
  handshake (the peer's code), protocol error (1002, 1007), limits (1008, 1009), timeouts or
  a lost connection (1006). Messages that arrived before the close are delivered first.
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
- Behind a proxy `ctx.remoteIP` is the proxy's address, so the per-IP penalty and ban hit
  all clients together. Take the client address from the header the proxy sets
  (`ctx.Header('X-Real-IP')`) and keep your own per-client limits; consider
  `banThreshold` high enough not to ban the proxy itself.
- Use `bindAll=true` only when the server faces the network directly (no TLS then: only
  `ws://`, acceptable for LAN or debugging).

## Client side

There is no client transport yet. A native client can be assembled from the parts that
exist: `TTCPClient` (`Apus.TCP`) for the socket, `WsNewClientKey` + `WsClientRequest` for
the upgrade request, `WsCheckResponse` for the answer, then a `TWsSession` in the client
role fed with the received bytes. `TWsTestClient` in `Base/tests/TestHttpServer.dpr` is a
working example of exactly that. Connecting to a `wss://` server needs TLS, which the
engine doesn't have.

A browser client is the standard `WebSocket` API:

```js
const ws=new WebSocket('wss://example.com/ws?ticket='+ticket,'game.v1');
ws.binaryType='arraybuffer';
ws.onmessage=e=>handle(e.data);
```

The second argument offers subprotocols; the server selects one with
`ctx.AcceptWebSocket('game.v1')` (it must be one of the offered, see
`ctx.Header('Sec-WebSocket-Protocol')`). Use a subprotocol name to version your protocol.

## Known limitations

- `Apus.TCP` logs every `recv`/`send` at Info level: with the default verbosity an active
  WebSocket fills the log quickly. Raise the log verbosity on a production server.
- No TLS, no permessage-deflate, no client transport (see above).
- No built-in login timeout for pattern 2 (see [Authorization](#2-authorize-by-the-first-message)).

## Reference

- `Apus.HttpServer`: `THttpContext.IsWebSocket`, `AcceptWebSocket`; `THttpServer.onWsMessage`,
  `onWsClose`, `WsSend`, `WsSendText`, `WsClose`, `WebSocket`, `WsPendingBytes`,
  `wsMaxMessageSize`, `wsMaxSendQueue`, `wsPingInterval`.
- `Apus.WebSocket`: `TWsSession` (limits, keepalive, state, `Receive`), `TWsMessage`,
  `WS_CLOSE_*` codes, handshake functions for a client.
- Tests: `Base/tests/TestHttpServer.dpr` (server with a client over TCP),
  `Base/tests/TestWebSocket.dpr` (protocol and session without sockets).
