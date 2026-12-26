# Networking in a standalone program

[Base manual](../README.md) · [API reference](../foundation_api_ref.md#networking) · [Workers and signals](runtime.md) · [Engine sessions](../../manual/networking.md)

Choose the unit that matches the messages your application already has.
Most of the socket classes make progress when you call `Poll`. A console
service needs a loop even when no user is typing.

| Requirement | Unit and first call | What remains in the application |
|---|---|---|
| Occasional download or form submission | [Apus.HttpRequests](../Apus.HttpRequests.pas) · `HTTPRequest` | Timeout, completion and handling late replies |
| HTTP endpoints or a WebSocket service | [Apus.HttpServer](../Apus.HttpServer.pas) · `THttpServer` | Routing, authorization, response and polling |
| Connect to a `ws://` server | [Apus.WSClient](../Apus.WSClient.pas) · `TWsClient.Connect` | Polling, callbacks and reconnection. This client has no `wss://` transport. |
| WebSocket over your own transport | [Apus.WebSocket](../Apus.WebSocket.pas) · `TWsParser` or `TWsSession` | Transport, I/O scheduling and connection lifetime |
| Custom byte stream | [Apus.TCP](../Apus.TCP.pas) · `TTCPClient` or `TTCPServer` | Message boundaries, queue limits and disconnection |
| Individual UDP datagrams | [Apus.Socket](../Apus.Socket.pas) · `TSocket` | Datagram size, loss, reordering and retries |

## Parse a frame without a socket

The server sends an unmasked text frame. The receiving parser uses the
client role.

```pascal
program ReadFrame;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Types,Apus.WebSocket;

var
  bytes:ByteArray;
  buf:TBuffer;
  parser:TWsParser;
  msg:TWsMessage;
begin
  bytes:=WsEncodeFrame(TWsOpcode.Text,String8('ready'),false);
  buf:=TBuffer.CreateFrom(bytes);
  parser.Init(TWsRole.Client,4096);
  if parser.Next(buf,msg)=TWsParseResult.Message then
    WriteLn(msg.Text);
end.
```

The output is `ready`. A real connection can deliver half a frame or
several frames in one read. Keep **one parser per connection**. Call
`Next` repeatedly and act on the result.

- `Message` supplies a complete message or a control frame. Control
  frames can arrive between fragments. `msg.AsBuffer` borrows `msg.data`.
  Keep the bytes alive or copy what you need before reusing `msg`.
- `NeedMore` leaves a partial frame unread. Preserve the unread tail,
  append newly received bytes, then build a fresh [buffer view](storage.md).
- `Error` leaves the parser in a failed state. Use `errorCode` and
  `errorText` for close handling and diagnostics. End the connection.

`4096` limits the assembled message in bytes. Use `TWsSession` for
session behavior above the parser. For the built-in `TWsClient`, call
`Poll` regularly on one thread. Its callbacks run there. Send after
`onOpen`, call `Close` to begin closing and let `Poll` return before
freeing the client. See the [client example](../../manual/websocket_server.md#client-side).

## Request and response lifetime

With `HTTPRequest`, empty post data selects GET. Register the completion
[event](runtime.md#deliver-notifications) first. Its tag carries the
request ID. `GetRequestResult` consumes a completed result, so give one
listener responsibility for reading it. Pass a pointer to an integer
for the HTTP response code and keep it separate from request status.
A successful 2xx response yields `httpStatusCompleted`. A failed request
yields `httpStatusFailed` and can still carry an HTTP code and body.
A code of zero means no HTTP status was available. Read `GetRequestError`
before consuming the result if you need the transport error.

On desktop, both clients send `User-Agent: ApusEngine/5` and request
uncompressed responses with `Accept-Encoding: identity`. Keep-alive
connections can be reused across requests to the same origin. For HTTPS
with FPC, include a TLS handler such as `opensslsockets` in the program
and deploy its runtime dependencies. Delphi on Windows uses WinINet.

Keep track of outstanding IDs. `CancelRequest` discards the result and
frees the slot immediately. Ignore queued signals for cancelled IDs.
On desktop, a worker already inside a blocking network call can continue
until that call returns or times out. It cannot publish a result to the
next owner of the slot. Consume or cancel every request. There are 20 slots.

`HTTPSyncRequestGet` blocks the caller. A positive timeout sets a deadline
in milliseconds. Zero leaves timing to the transport. Keep it off the UI
thread. `DoneHTTPrequests` waits for workers and closes shared transports.
Call it only when the application has stopped submitting requests.

On a server, `THttpContext` is valid during `onRequest`. Call `Respond`
or `RespondError` for an immediate answer. For long polling, call `Defer`
and keep the full 64-bit `THttpReqHandle` for the eventual response.
The handle expires when the request is answered, even if the connection
stays open. A WebSocket upgrade keeps the handle for the session.
For a WebSocket endpoint see
[upgrade and authorization](../../manual/websocket_server.md).

## Frame a TCP stream or read a datagram

`TTCPClient.Connect` can return with `connecting` set. Continue calling
`Poll`. The server defaults to loopback. In `onDataReceived(var buf)`,
the TCP layer consumes exactly the bytes you advance over. For a
length-prefixed message, read the header through a copy of the cursor.
Check the length against your limit. Only advance the original cursor
when the entire message is present. Loop while complete messages remain.
Copy data needed after the callback. Watch `SendQueueSize` when producing
data faster than a peer can receive it. A new connection starts with
empty buffers. You can reconnect from `onDisconnect`.

`TSocket.Accept` returns true only after it has set up a non-blocking
peer socket. On false, check the listener's `lastError`. A value of
`WSAEWOULDBLOCK` means there is no pending connection.

For `TSocket.ReceiveFrom` reset the size argument to buffer capacity
on each call. Success returns the received size and sender. IP is in
network byte order and port in host order. On failure check `lastError`.
Reserve more than the largest expected datagram because oversized packets
can be dropped or truncated. For game-level connections see the
[engine UDP transport](../../manual/networking.md#receive-a-data-block-over-udp).
