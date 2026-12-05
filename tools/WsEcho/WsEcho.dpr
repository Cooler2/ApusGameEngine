// WebSocket echo peer for conformance tests (Autobahn TestSuite) and checks from a browser.
// Every Text/Binary message is sent back as it came.
// Usage:
//   WsEcho [port] [-all] [-ping ms]
//     a server on Apus.HttpServer; port - default 9001; -all - listen on all interfaces
//     (default: 127.0.0.1 only); -ping - server ping after ms of silence, the pong is expected
//     within the same time (default: the server's 30 s and 15 s). Runs until killed (Ctrl+C).
//     http://127.0.0.1:9001/ opens echo.html: browser tests against this server.
//     Paths of the page: /info - settings for it, /report - it posts the results here (printed).
//     WebSocket paths: /small - message limit 1024, /reject - answered with 403,
//     /proto - selects the first subprotocol offered, any other - plain echo.
//   WsEcho -client ws://host:port [agent]
//     a client on Apus.WSClient against the Autobahn fuzzingserver: runs every case it offers,
//     then asks it to write the report. agent - the name in the report, default ApusWsClient
program WsEcho;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils, Apus.Core, Apus.Strings, Apus.Files, Apus.WebSocket, Apus.HttpServer, Apus.WSClient;

type
  TEcho=class
    lastText:String8; // client: the last text message received
    procedure OnRequest(ctx:THttpContext);
    procedure OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
    procedure OnClientMessage(client:TWsClient;const msg:TWsMessage);
  end;

var
  server:THttpServer;
  echo:TEcho;
  pingMs:integer; // -ping, 0 - server defaults

// echo.html: next to the executable, or in tools/WsEcho when it runs from bin64/ or bin/
function LoadPage(out page:String8):boolean;
var
  dir,fname:String8;
begin
  dir:=Files.GetPath(String8(ParamStr(0)));
  fname:=dir+'echo.html';
  if not Files.Exists(fname) then fname:=dir+'../tools/WsEcho/echo.html';
  result:=Files.Exists(fname);
  if result then page:=Files.LoadAsString(fname);
end;

procedure TEcho.OnRequest(ctx:THttpContext);
var
  protocol,page:String8;
  maxSize:integer;
begin
  if ctx.IsWebSocket then begin
    if ctx.uri='reject' then begin
      ctx.RespondError('403 Forbidden');
      exit;
    end;
    protocol:='';
    if (ctx.uri='proto') and (ctx.Header('Sec-WebSocket-Protocol')<>'') then
      protocol:=ctx.Header('Sec-WebSocket-Protocol').Split(',')[0].Trim;
    maxSize:=0;
    if ctx.uri='small' then maxSize:=1024;
    if ctx.AcceptWebSocket(protocol,maxSize) and (pingMs>0) then
      server.WebSocket(ctx.Handle).pongTimeout:=pingMs;
  end else
  if (ctx.uri='') or (ctx.uri='index.html') then begin
    if LoadPage(page) then ctx.Respond(page,'text/html; charset=utf-8')
    else ctx.Respond('Apus WebSocket echo server (echo.html not found)');
  end else
  if ctx.uri='info' then
    ctx.Respond('{"ping":'+IntToStr(pingMs)+'}','application/json')
  else
  if ctx.uri='report' then begin
    writeln(ctx.Param('text'));
    Flush(Output); // stdout may be a file: the report must show up at once
    ctx.Respond('ok');
  end else
    ctx.RespondError('404 Not Found');
end;

procedure TEcho.OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
begin
  if msg.opcode=TWsOpcode.Text then
    server.WsSendText(handle,msg.Text)
  else
    server.WsSend(handle,msg.data);
end;

procedure TEcho.OnClientMessage(client:TWsClient;const msg:TWsMessage);
begin
  if msg.opcode=TWsOpcode.Text then begin
    lastText:=msg.Text;
    client.SendText(lastText);
  end else
    client.Send(msg.data);
end;

procedure RunServer(port:integer;bindAll:boolean);
begin
  server:=THttpServer.Create(port,bindAll);
  // conformance suites send messages up to 16 MB, open hundreds of connections from one address
  server.wsMaxMessageSize:=64 shl 20;
  server.wsMaxSendQueue:=128 shl 20;
  server.requestPenalty:=0;
  if pingMs>0 then server.wsPingInterval:=pingMs;
  server.onRequest:=echo.OnRequest;
  server.onWsMessage:=echo.OnWsMessage;
  writeln('WebSocket echo on port ',port,BoolToStr(bindAll,' (all interfaces)',' (127.0.0.1)'));
  while true do begin
    server.Poll;
    Sleep(1);
  end;
end;

// Connect, echo until the connection ends; false if the server didn't accept the upgrade
function RunConnection(client:TWsClient;const url:String8;timeoutMs:integer):boolean;
var
  deadline:int64;
begin
  client.Connect(url);
  deadline:=CoreTime.Ticks+timeoutMs;
  while (client.state<>TWsClientState.Closed) and (CoreTime.Ticks<deadline) do begin
    client.Poll;
    Sleep(1);
  end;
  if client.state<>TWsClientState.Closed then begin
    writeln('  timeout: ',url);
    client.Close(WS_CLOSE_GOING_AWAY);
    while client.state<>TWsClientState.Closed do begin
      client.Poll;
      Sleep(1);
    end;
  end;
  result:=client.httpStatus=101;
end;

procedure RunClient(const baseUrl,agent:String8);
var
  client:TWsClient;
  count,i:integer;
  deadline:int64;
begin
  client:=TWsClient.Create;
  client.maxMessageSize:=64 shl 20;
  client.onMessage:=echo.OnClientMessage;
  // the fuzzingserver may still be starting
  deadline:=CoreTime.Ticks+30000;
  repeat
    echo.lastText:='';
    if RunConnection(client,baseUrl+'/getCaseCount',10000) and (echo.lastText<>'') then break;
    Sleep(500);
  until CoreTime.Ticks>deadline;
  count:=StrToIntDef(echo.lastText,0);
  if count=0 then begin
    writeln('No case count from ',baseUrl,': ',client.closeReason);
    ExitCode:=1;
    exit;
  end;
  writeln(count,' cases');
  for i:=1 to count do begin
    if not RunConnection(client,baseUrl+'/runCase?case='+IntToStr(i)+'&agent='+agent,120000) then
      writeln('  case ',i,' not opened: ',client.closeCode,' ',client.closeReason);
    if i mod 50=0 then writeln('  ',i,' done');
  end;
  RunConnection(client,baseUrl+'/updateReports?agent='+agent,60000);
  writeln('Reports updated');
  client.Free;
end;

var
  port,i:integer;
  bindAll:boolean;
begin
  echo:=TEcho.Create;
  if ParamStr(1)='-client' then begin
    if ParamCount>=3 then RunClient(ParamStr(2),ParamStr(3))
    else RunClient(ParamStr(2),'ApusWsClient');
    exit;
  end;
  port:=9001;
  bindAll:=false;
  pingMs:=0;
  i:=1;
  while i<=ParamCount do begin
    if ParamStr(i)='-all' then bindAll:=true
    else if ParamStr(i)='-ping' then begin
      inc(i);
      pingMs:=StrToIntDef(ParamStr(i),0);
    end else
      port:=StrToIntDef(ParamStr(i),port);
    inc(i);
  end;
  RunServer(port,bindAll);
end.
