// WebSocket echo server on Apus.HttpServer: a peer for conformance tests (Autobahn TestSuite)
// and manual checks from a browser. Every Text/Binary message is sent back as it came.
// Usage: WsEcho [port] [-all]
//   port - default 9001; -all - listen on all interfaces (default: 127.0.0.1 only)
// Runs until killed (Ctrl+C).
program WsEcho;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils, Apus.Core, Apus.WebSocket, Apus.HttpServer;

type
  TEcho=class
    procedure OnRequest(ctx:THttpContext);
    procedure OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
  end;

var
  server:THttpServer;

procedure TEcho.OnRequest(ctx:THttpContext);
begin
  if ctx.IsWebSocket then
    ctx.AcceptWebSocket
  else
    ctx.Respond('Apus WebSocket echo server');
end;

procedure TEcho.OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
begin
  if msg.opcode=TWsOpcode.Text then
    server.WsSendText(handle,msg.Text)
  else
    server.WsSend(handle,msg.data);
end;

var
  echo:TEcho;
  port,i:integer;
  bindAll:boolean;
begin
  port:=9001;
  bindAll:=false;
  for i:=1 to ParamCount do
    if ParamStr(i)='-all' then bindAll:=true
    else port:=StrToIntDef(ParamStr(i),port);
  echo:=TEcho.Create;
  server:=THttpServer.Create(port,bindAll);
  // conformance suites send messages up to 16 MB, open hundreds of connections from one address
  server.wsMaxMessageSize:=64 shl 20;
  server.wsMaxSendQueue:=128 shl 20;
  server.requestPenalty:=0;
  server.onRequest:=echo.OnRequest;
  server.onWsMessage:=echo.OnWsMessage;
  writeln('WebSocket echo on port ',port,BoolToStr(bindAll,' (all interfaces)',' (127.0.0.1)'));
  while true do begin
    server.Poll;
    Sleep(1);
  end;
end.
