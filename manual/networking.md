# Networking and session ownership

[Manual](README.md) · Part V · [Previous](audio.md) · [Next](websocket_server.md)

Choose the unit according to who owns the protocol and which part of
your program can service it. A leaderboard request, a game session and
a live monitoring connection have different lifetimes.

| Task | Start with | Application responsibility |
|---|---|---|
| Fetch or submit one document | [Apus.HttpRequests](../Base/Apus.HttpRequests.pas) | Track request ID, timeout, response and cancellation |
| Serve requests from a tool or service | [Apus.HttpServer](../Base/Apus.HttpServer.pas) | Poll and dispatch requests, bound handler work |
| Exchange messages with an existing WebSocket peer | [Apus.WSClient](../Base/Apus.WSClient.pas), [Apus.WebSocket](../Base/Apus.WebSocket.pas) | Use the client transport or integrate the protocol with a transport. See [server and client](websocket_server.md). |
| Run a game session with login and message delivery over HTTP | [HttpGameClient](../Apus.Engine.HttpGameClient.pas), [HttpGameServer](../Apus.Engine.HttpGameServer.pas) | Account provider, session state, game rules and message format |
| Use engine connections over UDP | [UdpTransport](../Apus.Engine.UdpTransport.pas) | Manage connection and message lifetimes. See [UDP tests](../tests/TestUdpTransport.dpr). |
| Implement your own byte stream | [Apus.TCP](../Base/Apus.TCP.pas), [Apus.Socket](../Base/Apus.Socket.pas) | Define message framing, size limits and behavior on partial reads and disconnects. See [TCP tests](../Base/tests/TestTCP.dpr). |

## Handle a single request

`HTTPRequest` returns an ID. An empty `postdata` selects GET. Supply an
event name to receive the ID in the completion signal's tag. Register
the handler before starting requests. In a UI, record which operation
and which document revision the ID belongs to. A reply can arrive after
another document has been opened.

`GetRequestResult` returns the request status and fills the response.
Pass a pointer for the HTTP status when you also need the server's code.
Reading a completed result consumes it. Give one handler responsibility
for doing so and pass the decoded value to other consumers. Use
`CancelRequest` for requests no longer needed. Keep blocking
`HTTPSyncRequestGet` off a window thread.

## Receive a data block over UDP

`NetInit(port)` starts the transport thread and binds a socket. Use zero
to let the system choose the local port. A `TConnection` can accept or
connect and then send blocks with `SendData`. The transport delivers
`NET\Conn\UserMsg` with a short-lived handle. Use `GetMsg` promptly and
copy the bytes if they must outlive processing. Connection notifications
instead carry the connection pointer.

If you install `onUserMsg`, the callback runs on the network thread in
place of that signal. Copy the data before returning. Balance `NetInit`
with `NetDone` outside the network thread. The final call waits for that
thread to exit.

## Follow one game message

The [Networking demo](../demo/2-features/Networking/NetworkingApp.pas)
runs a local chat. From the repository root build `Networking` and
launch it without arguments. The server starts a client. Press **C**
in the server window to add another. For separate launches use
`-server`, `-client 1` and `-client 2` on the respective processes.
The demo connects to loopback on port 18790. The client unit stores
one session in global state, so two windows in one process would
share the same client.

1. [NetServerScene](../demo/2-features/Networking/NetServerScene.pas)
   supplies an in-memory `IAccountProvider` and constructs `TGameServer`.
   It calls `server.Poll` from `Process`. Login, logout and message
   callbacks run as part of that call. A long handler delays all three.
2. [NetClientScene](../demo/2-features/Networking/NetClientScene.pas)
   registers `NET\Conn3\` with `emQueued` from its first `Process`.
   That selects the window thread for delivery. Registering from startup
   `Load` would select the control thread. `Connect` returns before login.
3. `Connected` as a **signal** reports a transport connection. The demo
   waits for `Logged` to show an authorized session. The **function**
   `Connected` tells the caller whether it can use `SendData`.
4. Submitting a line calls `SendData(['msg',text])`. The server gets
   the sender's ID separately, reads the fields and broadcasts the
   message with the sender's name. It queues the line for the sender too.
5. The client receives `DataReceived`. The tag is a message handle.
   Call `GetNetMessage(integer(tag),reader)` and read the fields in order
   with `reader.NextStr`. The demo displays the returned line once.
   Displaying a second local copy on submit would duplicate it.

The demo uses test accounts and a fixed password for local experiments.
Keep the demo listener on loopback. A deployed service needs its own
account and transport design.

## Plan for failure and shutdown

- A game server driven by a scene stops polling when that scene freezes.
  Keep polling in a longer-lived owner if clients must remain connected
  while the user changes screens.
- Distinguish refusal (`AccessDenied`) from interruption
  (`ConnectionBroken`). Refresh authoritative state after reconnecting.
  A timeout alone cannot tell you whether the other end applied an order.
  For retryable orders include an application ID and handle duplicates.
- Bound outgoing work while the peer is slow. For streaming updates
  consider replacing obsolete positions with the latest snapshot.
  Preserve commands whose order matters. See [WebSocket limits](websocket_server.md#limits-and-memory).
- Disconnect the client and remove its event handler while the receiver
  is still valid. Free the server from the owner that drives `Poll`.
  See [signals and jobs](jobs.md) for shutdown across threads.

## Test without windows

The [loopback test](../tests/TestHttpGameClient.dpr) drives the same
session units without a GUI. With port 18789 available on Windows x64,
run the following from the repository root.

```powershell
.\build.cmd tests\TestHttpGameClient.dpr
.\bin64\TestHttpGameClient.exe
```

It checks login, both directions of message delivery, broadcast, logout
and the final online count. If this succeeds while a scene remains stuck,
check its `Process` calls and the thread that registered the queued handler.

**Next** · [WebSocket server and client](websocket_server.md)
