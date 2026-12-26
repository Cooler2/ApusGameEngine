{$APPTYPE CONSOLE}
program TestHttpServer;
uses
  SysUtils, Classes, {$IFDEF FPC}ZStream{$ELSE}System.ZLib{$ENDIF},
  Apus.Core,
  Apus.Types,
  Apus.Strings,
  Apus.Conv,
  Apus.TCP,
  Apus.WebSocket,
  Apus.WSClient,
  Apus.HttpServer;

{$INCLUDE Test.inc}

const
  SERVER_PORT=38080;
  BIG_SIZE=8 shl 20; // bigger than the socket buffers on Linux; Windows takes it whole

var
  gHandlerRan:boolean;
  gLastHandle:THttpReqHandle;
  gLastResponse:String8;     // the whole raw response of the last DoRequest
  gServer:THttpServer;
  // WebSocket side of the router
  gWsHandle:THttpReqHandle;  // the last accepted WebSocket
  gWsClosed:boolean;         // onWsClose was called
  gWsCloseCount:integer;
  gWsCloseCode:word;
  gWsCloseReason:String8;

type
  // onRequest/onDeferExpired are "of object" — route through a small object.
  TRouter=class
    procedure OnRequest(ctx:THttpContext);
    function  OnDeferExpired(handle:THttpReqHandle):String8;
    procedure OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
    procedure OnWsClose(handle:THttpReqHandle;code:word;const reason:String8);
  end;

  // Collects every byte the server sends back.
  TCollectClient=class(TTCPClient)
    store:String8;   // capacity grows by doubling: megabytes arrive without quadratic copying
    size:integer;
    procedure onDataReceived(var buf:TBuffer); override;
    function response:String8; // what has arrived so far
  end;

  // Records the events of a TWsClient
  TClientLog=class
    log:String8;          // 'open;', 'msg:<text>;', 'bin:<size>;', 'close:<code> <reason>;'
    opens,closes:integer;
    lastBinary:ByteArray;
    reconnectUrl:String8; // onClose connects here once, then clears it
    closeOnText:String8;  // onMessage calls Close on this text
    raiseOnText:String8;  // onMessage raises Session.maxMessageSize to 64 KB on this text
    procedure Reset;
    procedure OnOpen(client:TWsClient);
    procedure OnMessage(client:TWsClient;const msg:TWsMessage);
    procedure OnClose(client:TWsClient;code:word;const reason:String8);
  end;

function ProtocolOfferedTest(const offered,protocol:String8):boolean;
var
  list:Strings8;
  i:integer;
begin
  result:=false;
  list:=offered.Split(',');
  for i:=0 to high(list) do
    if list[i].Trim=protocol then exit(true);
end;

procedure TRouter.OnRequest(ctx:THttpContext);
begin
  gHandlerRan:=true;
  if ctx.uri='echo' then
    ctx.Respond(ctx.method+' a='+ctx.Param('a')+' b='+ctx.Param('b'))
  else if ctx.uri='compress' then
    ctx.Respond('short','text/plain','',csForce)
  else if ctx.uri='auto' then
    ctx.Respond(ctx.Param('text'),'text/plain','',csAuto)
  else if ctx.uri='form' then
    ctx.Respond('name='+ctx.Param('name'))
  else if ctx.uri='raw' then
    ctx.Respond(ctx.body)
  else if ctx.uri='defer' then begin
    gLastHandle:=ctx.Handle;
    ctx.Defer(10000); // long; the test completes it explicitly
  end
  else if ctx.uri='expire' then begin
    gLastHandle:=ctx.Handle;
    ctx.Defer(200); // short; let it time out via OnDeferExpired
  end
  else if ctx.uri='ws' then begin
    // authorized before the upgrade: a cookie or a token in the query
    if (ctx.Cookie('session')='secret') or (ctx.Param('token')='secret') then begin
      if ProtocolOfferedTest(ctx.Header('Sec-WebSocket-Protocol'),'game.v1') then
        ctx.AcceptWebSocket('game.v1')
      else
        ctx.AcceptWebSocket;
      gWsHandle:=ctx.Handle;
    end else
      ctx.RespondError('403 Forbidden');
  end
  else if ctx.uri='wsopen' then begin
    // authorized later, by the first message: tiny limit and a deadline until then
    if ctx.AcceptWebSocket('',16) then begin
      gWsHandle:=ctx.Handle;
      gServer.WsSetDeadline(ctx.Handle,500);
    end;
  end
  else if (ctx.uri='') and ctx.IsWebSocket and (ctx.Param('token')='secret') then
    ctx.AcceptWebSocket // the root: for ws://host:port?query
  else if ctx.uri='wsbadproto' then
    ctx.AcceptWebSocket('nope') // a programmer error: not offered by the client
  else if ctx.uri='ip' then
    ctx.Respond(Conv.FormatIp(ctx.remoteIP)+' '+Conv.FormatIp(gServer.RemoteIP(ctx.Handle)))
  else if ctx.uri='big' then
    ctx.Respond(StringOfChar(AnsiChar('b'),BIG_SIZE))
  else
    ctx.RespondError('404 Not Found');
end;

function TRouter.OnDeferExpired(handle:THttpReqHandle):String8;
begin
  result:='EXPIRED-BODY';
end;

procedure TRouter.OnWsMessage(handle:THttpReqHandle;const msg:TWsMessage);
begin
  if msg.opcode=TWsOpcode.Binary then
    gServer.WsSend(handle,msg.data)
  else if msg.Text='close' then
    gServer.WsClose(handle,WS_CLOSE_NORMAL,'bye')
  else if msg.Text='burst' then begin // several messages in one go
    gServer.WsSendText(handle,'one');
    gServer.WsSendText(handle,StringOfChar(AnsiChar('x'),5000));
    gServer.WsSendText(handle,'three');
  end else if msg.Text='burstclose' then begin
    gServer.WsSendText(handle,'one');
    gServer.WsSendText(handle,'two');
    gServer.WsClose(handle,WS_CLOSE_NORMAL,'bye');
  end
  else if msg.Text='login secret' then begin
    gServer.WsSetDeadline(handle,0);
    gServer.WebSocket(handle).maxMessageSize:=65536;
    gServer.WsSendText(handle,'ok');
  end else
    gServer.WsSendText(handle,'echo:'+msg.Text);
end;

procedure TRouter.OnWsClose(handle:THttpReqHandle;code:word;const reason:String8);
begin
  Check(gServer.IsAlive(handle),'handle valid inside onWsClose');
  if handle<>gWsHandle then exit; // a connection of an earlier test, closing late
  gWsClosed:=true;
  inc(gWsCloseCount);
  gWsCloseCode:=code;
  gWsCloseReason:=reason;
end;

procedure TCollectClient.onDataReceived(var buf:TBuffer);
begin
  if buf.size<=0 then exit;
  if size+buf.size>length(store) then SetLength(store,Max(size+buf.size,length(store)*2));
  move(buf.data^,store[size+1],buf.size);
  inc(size,buf.size);
  buf.Skip(buf.size);
end;

function TCollectClient.response:String8;
begin
  result:=copy(store,1,size);
end;

// Parse a (possibly partial) HTTP response. Returns true when a full message
// (headers + Content-Length body) is present; fills statusLine and body.
function ResponseComplete(const r:String8;out statusLine,body:String8):boolean;
var
  p,clp,cl,lineEnd:integer;
  head,lenLine:String8;
begin
  result:=false; statusLine:=''; body:='';
  p:=r.IndexOf(#13#10#13#10);
  if p=0 then exit;
  head:=copy(r,1,p-1);
  lineEnd:=head.IndexOf(#13#10);
  if lineEnd>0 then statusLine:=copy(head,1,lineEnd-1)
  else statusLine:=head;
  cl:=0;
  clp:=head.ToLower.IndexOf('content-length:');
  if clp>0 then begin
    lenLine:=copy(head,clp+15,length(head));
    lineEnd:=lenLine.IndexOf(#13#10);
    if lineEnd>0 then SetLength(lenLine,lineEnd-1);
    cl:=lenLine.Trim.ToInteger;
  end;
  if length(r)-(p+3)>=cl then begin
    body:=copy(r,p+4,cl);
    result:=true;
  end;
end;

// Send one raw HTTP request on a fresh connection and wait for a full response.
// onParkedRespond>=0: once the handler has parked the request, complete it from
// the server side with this handle's response (tests deferred long-poll).
function DoRequest(server:THttpServer;const rawRequest:String8;
  out statusLine,body:String8;timeoutMs:integer;completeDeferred:boolean):boolean;
var
  client:TCollectClient;
  wb:TBuffer;
  deadline:int64;
  responded:boolean;
begin
  result:=false; statusLine:=''; body:='';
  gHandlerRan:=false; gLastHandle:=0;
  responded:=false;
  client:=TCollectClient.Create;
  try
    client.Connect('127.0.0.1:'+IntToStr(SERVER_PORT),-1); // non-blocking; pumped below
    deadline:=CoreTime.Ticks+timeoutMs;
    // 1) wait until the connection is established (server must Poll to accept)
    while (not client.connected) and (not client.disconnected) and (CoreTime.Ticks<deadline) do begin
      server.Poll;
      client.Poll;
      Sleep(1);
    end;
    if not client.connected then exit;
    // 2) send the request, then pump until a full response arrives
    wb.CreateFrom(rawRequest);
    client.SendData(wb);
    while CoreTime.Ticks<deadline do begin
      server.Poll;
      client.Poll;
      if completeDeferred and (not responded) and gHandlerRan and (gLastHandle<>0) then begin
        server.Respond(gLastHandle,'LATE-DATA');
        responded:=true;
      end;
      if ResponseComplete(client.response,statusLine,body) then begin
        gLastResponse:=client.response;
        result:=true;
        exit;
      end;
      Sleep(1);
    end;
  finally
    client.Disconnect;
    client.Free;
  end;
end;

procedure TestGetQuery(server:THttpServer);
var st,body:String8;
begin
  StartTest('GET with query params');
  if DoRequest(server,'GET /echo?a=1&b=two HTTP/1.1'#13#10'Host: x'#13#10#13#10,
       st,body,3000,false) then begin
    Check(st.Contains('200'),'status not 200: '+st);
    Check(body='GET a=1 b=two','wrong echo body: ['+body+']');
  end else
    Check(false,'no response to GET');
  EndTest;
end;

procedure TestCompression(server:THttpServer);
var
  source:TMemoryStream;
  decoder:TDecompressionStream;
  decoded,st,body:String8;

  procedure Request(const path,accept:String8;encoded:boolean);
  begin
    Check(DoRequest(server,'GET /'+path+' HTTP/1.1'#13#10'Host: x'#13#10+
      'Accept-Encoding: '+accept+#13#10#13#10,st,body,3000,false),'response');
    Check(gLastResponse.Contains('Content-Encoding: deflate')=encoded,'encoding for '+path);
    Check(gLastResponse.Contains('Vary: Accept-Encoding'),'vary header');
  end;

begin
  StartTest('HTTP deflate negotiation and body');
  Request('compress','gzip, deflate',true);
  source:=TMemoryStream.Create;
  try
    if body<>'' then source.WriteBuffer(body[1],length(body));
    source.Position:=0;
    decoder:=TDecompressionStream.Create(source);
    try
      SetLength(decoded,5);
      decoder.ReadBuffer(decoded[1],5);
      Check(decoded='short','deflate round trip');
    finally
      decoder.Free;
    end;
  finally
    source.Free;
  end;
  Request('compress','*, deflate;q=0',false);
  Request('compress','gzip',false);
  Request('auto?text=tiny','deflate',false);
  Request('auto?text='+String8(StringOfChar('z',512)),'deflate',true);
  EndTest;
end;

procedure TestPostUrlEncoded(server:THttpServer);
var st,body,req,payload:String8;
begin
  StartTest('POST urlencoded form');
  payload:='name=Alice';
  req:='POST /form HTTP/1.1'#13#10+
       'Host: x'#13#10+
       'Content-Type: application/x-www-form-urlencoded'#13#10+
       'Content-Length: '+IntToStr(length(payload))+#13#10#13#10+payload;
  if DoRequest(server,req,st,body,3000,false) then begin
    Check(st.Contains('200'),'status not 200: '+st);
    Check(body='name=Alice','wrong form echo: ['+body+']');
  end else
    Check(false,'no response to POST form');
  EndTest;
end;

procedure TestPostRawBody(server:THttpServer);
var st,body,req,payload:String8;
begin
  StartTest('POST raw body echo');
  payload:='line1'#13#10'line2~payload';
  req:='POST /raw HTTP/1.1'#13#10+
       'Host: x'#13#10+
       'Content-Type: text/plain'#13#10+
       'Content-Length: '+IntToStr(length(payload))+#13#10#13#10+payload;
  if DoRequest(server,req,st,body,3000,false) then begin
    Check(st.Contains('200'),'status not 200: '+st);
    Check(body=payload,'raw body not echoed verbatim: ['+body+']');
  end else
    Check(false,'no response to raw POST');
  EndTest;
end;

procedure TestKeepAliveHandles(server:THttpServer);
var
  client:TCollectClient;
  buf:TBuffer;
  req:String8;
  old:THttpReqHandle;
  deadline:int64;
begin
  StartTest('Deferred replies belong to one request, including pipelined requests');
  client:=TCollectClient.Create;
  try
    client.Connect('127.0.0.1:'+IntToStr(SERVER_PORT),2000);
    gLastHandle:=0;
    req:='GET /expire HTTP/1.1'#13#10'Host: x'#13#10#13#10+
         'GET /defer HTTP/1.1'#13#10'Host: x'#13#10#13#10;
    buf.CreateFrom(req);
    client.SendData(buf);
    deadline:=CoreTime.Ticks+3000;
    repeat
      server.Poll;
      client.Poll;
      Sleep(1);
    until (gLastHandle<>0) or (CoreTime.Ticks>deadline);
    old:=gLastHandle;
    Check(server.IsAlive(old),'first request parked');
    repeat
      server.Poll;
      client.Poll;
      Sleep(1);
    until ((gLastHandle<>old) and client.response.Contains('EXPIRED-BODY')) or
      (CoreTime.Ticks>deadline);
    Check((gLastHandle<>old) and not server.IsAlive(old) and server.IsAlive(gLastHandle),
      'second request dispatched after expiry');
    server.Respond(old,'STALE');
    server.Respond(gLastHandle,'CURRENT');
    repeat
      server.Poll;
      client.Poll;
      Sleep(1);
    until client.response.Contains('CURRENT') or (CoreTime.Ticks>deadline);
    Check(client.response.Contains('CURRENT') and not client.response.Contains('STALE'),
      'late response ignored');
    Check(not server.IsAlive(gLastHandle),'completed handle retired');
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestDeferredLongPoll(server:THttpServer);
var st,body:String8;
begin
  StartTest('deferred long-poll (server push)');
  if DoRequest(server,'GET /defer HTTP/1.1'#13#10'Host: x'#13#10#13#10,
       st,body,3000,true) then begin
    Check(st.Contains('200'),'status not 200: '+st);
    Check(body='LATE-DATA','deferred body wrong: ['+body+']');
  end else
    Check(false,'no response to deferred poll');
  EndTest;
end;

procedure TestDeferExpiry(server:THttpServer);
var st,body:String8;
begin
  StartTest('deferred timeout -> onDeferExpired');
  if DoRequest(server,'GET /expire HTTP/1.1'#13#10'Host: x'#13#10#13#10,
       st,body,3000,false) then begin
    Check(st.Contains('200'),'status not 200: '+st);
    Check(body='EXPIRED-BODY','expiry body wrong: ['+body+']');
  end else
    Check(false,'no response on defer expiry');
  EndTest;
end;

procedure TestNotFound(server:THttpServer);
var st,body:String8;
begin
  StartTest('unknown route -> 404');
  if DoRequest(server,'GET /nope HTTP/1.1'#13#10'Host: x'#13#10#13#10,
       st,body,3000,false) then
    Check(st.Contains('404'),'expected 404, got: '+st)
  else
    Check(false,'no response to unknown route');
  EndTest;
end;


// ============================================================================
//  WebSocket
// ============================================================================
function Bytes3(a,b,c:byte):ByteArray;
begin
  SetLength(result,3);
  result[0]:=a; result[1]:=b; result[2]:=c;
end;

function StrOfBytes(const data:ByteArray):String8;
begin
  SetLength(result,length(data));
  if length(data)>0 then move(data[0],result[1],length(data));
end;

type
  // A WebSocket client over TTCPClient: handshake, then a TWsSession
  TWsTestClient=class(TTCPClient)
    key,protocols,protocol,error:String8;
    handshake:TWsHandshakeResult;
    session:TWsSession;
    destructor Destroy; override;
    procedure onDataReceived(var buf:TBuffer); override;
    procedure Pump(readSocket:boolean=true); // poll the socket, send the session output
    procedure SendRaw(const st:String8);
  end;

destructor TWsTestClient.Destroy;
begin
  session.Free;
  inherited;
end;

procedure TWsTestClient.onDataReceived(var buf:TBuffer);
begin
  if handshake=TWsHandshakeResult.NeedMore then begin
    handshake:=WsCheckResponse(buf,key,protocols,protocol,error);
    if handshake=TWsHandshakeResult.Rejected then buf.Skip(buf.BytesLeft);
    if handshake<>TWsHandshakeResult.Accepted then exit;
    session:=TWsSession.Create(TWsRole.Client);
  end;
  session.Feed(buf);
end;

procedure TWsTestClient.Pump(readSocket:boolean);
var
  data:ByteArray;
  buf:TBuffer;
begin
  if readSocket then Poll;
  if (session<>nil) and connected and session.TakeOutput(data) then begin
    buf.Create(@data[0],length(data));
    SendData(buf);
  end;
end;

procedure TWsTestClient.SendRaw(const st:String8);
var buf:TBuffer;
begin
  buf.CreateFrom(st);
  SendData(buf);
end;

procedure PumpBoth(client:TWsTestClient;readClient:boolean=true);
begin
  gServer.Poll;
  if client<>nil then client.Pump(readClient);
  Sleep(1);
end;

// Connect and send the upgrade request (+ extra bytes right behind it); wait for the verdict
function WsConnect(const path,extraHeaders,protocols:String8;const tail:String8=''):TWsTestClient;
var
  deadline:int64;
begin
  gWsHandle:=0;
  gWsClosed:=false;
  gWsCloseCount:=0;
  gWsCloseCode:=0;
  gWsCloseReason:='';
  result:=TWsTestClient.Create;
  result.Connect('127.0.0.1:'+IntToStr(SERVER_PORT),-1);
  deadline:=CoreTime.Ticks+3000;
  while not result.connected and not result.disconnected and (CoreTime.Ticks<deadline) do
    PumpBoth(result);
  if not result.connected then exit;
  result.key:=WsNewClientKey;
  result.protocols:=protocols;
  result.SendRaw(WsClientRequest('127.0.0.1',path,result.key,protocols,extraHeaders)+tail);
  while (result.handshake=TWsHandshakeResult.NeedMore) and result.connected and
    (CoreTime.Ticks<deadline) do PumpBoth(result);
end;

// Pump until the client has a message or the time is out
function WsWaitMessage(client:TWsTestClient;out msg:TWsMessage;timeoutMs:integer=2000):boolean;
var
  deadline:int64;
begin
  deadline:=CoreTime.Ticks+timeoutMs;
  repeat
    if (client.session<>nil) and client.session.Receive(msg) then exit(true);
    PumpBoth(client);
  until CoreTime.Ticks>=deadline;
  result:=false;
end;

procedure WsWaitClosed(client:TWsTestClient;timeoutMs:integer=2000;readClient:boolean=true);
var
  deadline:int64;
begin
  deadline:=CoreTime.Ticks+timeoutMs;
  while not gWsClosed and (CoreTime.Ticks<deadline) do PumpBoth(client,readClient);
end;

{ TClientLog }

procedure TClientLog.Reset;
begin
  log:=''; opens:=0; closes:=0; lastBinary:=nil; reconnectUrl:=''; closeOnText:=''; raiseOnText:='';
end;

procedure TClientLog.OnOpen(client:TWsClient);
begin
  inc(opens);
  log:=log+'open;';
end;

procedure TClientLog.OnMessage(client:TWsClient;const msg:TWsMessage);
begin
  if msg.opcode=TWsOpcode.Text then begin
    if length(msg.data)>100 then log:=log+'text:'+IntToStr(length(msg.data))+';'
      else log:=log+'msg:'+msg.Text+';';
    if (closeOnText<>'') and (msg.Text=closeOnText) then client.Close;
    if (raiseOnText<>'') and (msg.Text=raiseOnText) then client.Session.maxMessageSize:=65536;
  end else begin
    lastBinary:=msg.data;
    log:=log+'bin:'+IntToStr(length(msg.data))+';';
  end;
end;

procedure TClientLog.OnClose(client:TWsClient;code:word;const reason:String8);
var url:String8;
begin
  inc(closes);
  log:=log+'close:'+IntToStr(code)+' '+reason+';';
  if reconnectUrl<>'' then begin
    url:=reconnectUrl;
    reconnectUrl:='';
    client.Connect(url);
  end;
end;

// A raw upgrade request; headers - Host and the rest, each with CRLF
function UpgradeRequest(const path,headers:String8):String8;
begin
  result:='GET '+path+' HTTP/1.1'#13#10+headers+'Upgrade: websocket'#13#10'Connection: Upgrade'#13#10+
    'Sec-WebSocket-Version: 13'#13#10'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ=='#13#10#13#10;
end;

procedure TestWsEcho;
var
  client:TWsTestClient;
  msg:TWsMessage;
begin
  StartTest('WebSocket: upgrade with a cookie, echo');
  client:=WsConnect('/ws','Cookie: session=secret'#13#10,'chat, game.v1');
  try
    Check(client.handshake=TWsHandshakeResult.Accepted,'upgrade accepted: '+client.error);
    if client.handshake=TWsHandshakeResult.Accepted then begin
      Check(client.protocol='game.v1','subprotocol selected');
      Check(gServer.WebSocket(gWsHandle)<>nil,'session by handle');
      client.session.SendText('hello');
      Check(WsWaitMessage(client,msg) and (msg.Text='echo:hello'),'text echo');
      client.session.Send(Bytes3(1,2,3));
      Check(WsWaitMessage(client,msg) and (msg.opcode=TWsOpcode.Binary) and (length(msg.data)=3) and
        (msg.data[2]=3),'binary echo');
      // client-initiated close: the server echoes and drops TCP
      client.session.Close(WS_CLOSE_NORMAL,'done');
      WsWaitClosed(client);
      Check(gWsClosed and (gWsCloseCode=WS_CLOSE_NORMAL) and (gWsCloseReason='done'),
        'onWsClose with the peer''s code and reason');
      while client.connected and not client.disconnected and gServer.IsAlive(gWsHandle) do PumpBoth(client);
      PumpBoth(client);
      Check(client.session.state=TWsState.Closed,'client got the echo');
      Check(not gServer.IsAlive(gWsHandle) and (gServer.WebSocket(gWsHandle)=nil),'connection released');
      Check(gWsCloseCount=1,'onWsClose once');
    end;
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestWsAuth;
var
  client:TWsTestClient;
  st,body:String8;
  msg:TWsMessage;
  big:String8;
begin
  StartTest('WebSocket: authorization and bad requests');
  client:=WsConnect('/ws','','');
  try
    Check((client.handshake=TWsHandshakeResult.Rejected) and client.error.Contains('403'),
      'no credentials: 403 ('+client.error+')');
  finally
    client.Free;
  end;
  client:=WsConnect('/ws?token=secret','','');
  try
    Check((client.handshake=TWsHandshakeResult.Accepted) and (client.protocol=''),'token in the query');
  finally
    client.Free;
  end;
  if DoRequest(gServer,'GET /ws?token=secret HTTP/1.1'#13#10'Host: x'#13#10'Upgrade: websocket'#13#10+
      'Connection: Upgrade'#13#10'Sec-WebSocket-Version: 8'#13#10+
      'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ=='#13#10#13#10,st,body,3000,false) then
    Check(st.Contains('426') and gLastResponse.Contains(#13#10'Sec-WebSocket-Version: 13'#13#10),
      'old version: 426 with the supported version')
  else
    Check(false,'no response to version 8');
  if DoRequest(gServer,'GET /ws?token=secret HTTP/1.1'#13#10'Host: x'#13#10'Upgrade: websocket'#13#10+
      'Connection: Upgrade'#13#10'Sec-WebSocket-Version: 13'#13#10#13#10,st,body,3000,false) then
    Check(st.Contains('400'),'no key: 400, got '+st)
  else
    Check(false,'no response without a key');
  if DoRequest(gServer,'GET /ws?token=secret HTTP/1.0'#13#10'Host: x'#13#10'Upgrade: websocket'#13#10+
      'Connection: Upgrade'#13#10'Sec-WebSocket-Version: 13'#13#10+
      'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ=='#13#10#13#10,st,body,3000,false) then
    Check(st.Contains('400'),'HTTP/1.0: 400, got '+st)
  else
    Check(false,'no response to HTTP/1.0');
  if DoRequest(gServer,UpgradeRequest('/ws?token=secret',''),st,body,3000,false) then
    Check(st.Contains('400'),'no Host: 400, got '+st)
  else
    Check(false,'no response without Host');
  if DoRequest(gServer,UpgradeRequest('/ws?token=secret','Host: x'#13#10+
      'Sec-WebSocket-Key: AAAAAAAAAAAAAAAAAAAAAA=='#13#10),st,body,3000,false) then
    Check(st.Contains('400'),'two keys: 400, got '+st)
  else
    Check(false,'no response to two keys');
  if DoRequest(gServer,UpgradeRequest('/wsbadproto','Host: x'#13#10'Sec-WebSocket-Protocol: chat'#13#10),
      st,body,3000,false) then
    Check(st.Contains('500'),'a subprotocol the client didn''t offer: 500, got '+st)
  else
    Check(false,'no response to a bad subprotocol');
  // the offer may come in several header lines
  if DoRequest(gServer,UpgradeRequest('/ws?token=secret','Host: x'#13#10'Sec-WebSocket-Protocol: chat'#13#10+
      'Sec-WebSocket-Protocol: game.v1'#13#10),st,body,3000,false) then
    Check(st.Contains('101') and gLastResponse.Contains(#13#10'Sec-WebSocket-Protocol: game.v1'#13#10),
      'subprotocol offered in the second header line: '+st)
  else
    Check(false,'no response to a split offer');
  EndTest;

  StartTest('WebSocket: authorization by the first message');
  big:=StringOfChar(AnsiChar('x'),100);
  client:=WsConnect('/wsopen','','');
  try
    Check(client.handshake=TWsHandshakeResult.Accepted,'accepted');
    if client.handshake=TWsHandshakeResult.Accepted then begin
      client.session.SendText('login secret');
      Check(WsWaitMessage(client,msg) and (msg.Text='ok'),'login');
      client.session.SendText(big);
      Check(WsWaitMessage(client,msg) and (length(msg.data)=105),'long message after login');
    end;
  finally
    client.Free;
  end;
  client:=WsConnect('/wsopen','','');
  try
    if client.handshake=TWsHandshakeResult.Accepted then begin
      // the login and a long message in one write: the limit raised by the login applies
      // to the very next message, however TCP groups them
      client.session.SendText('login secret');
      client.session.SendText(big);
      client.Pump(false);
      Check(WsWaitMessage(client,msg) and (msg.Text='ok'),'login');
      Check(WsWaitMessage(client,msg) and (length(msg.data)=105),'long message in the same write');
      Check(not gWsClosed,'not closed');
    end else
      Check(false,'not accepted');
  finally
    client.Free;
  end;
  client:=WsConnect('/wsopen','','');
  try
    if client.handshake=TWsHandshakeResult.Accepted then begin
      client.session.SendText(big);
      WsWaitClosed(client);
      Check(gWsClosed and (gWsCloseCode=WS_CLOSE_TOO_BIG),'long message before login: 1009');
      WsWaitMessage(client,msg,300);
      Check((client.session.state=TWsState.Closed) and (client.session.closeCode=WS_CLOSE_TOO_BIG),
        'the client got 1009');
    end else
      Check(false,'not accepted');
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestWsServerClose;
var
  client:TWsTestClient;
  msg:TWsMessage;
begin
  StartTest('WebSocket: frames behind the request, server-initiated close');
  // a frame in the same packet as the upgrade request; its echo may share a packet with the 101
  client:=WsConnect('/ws?token=secret','','',
    StrOfBytes((WsEncodeFrame(TWsOpcode.Text,String8('early'),true))));
  try
    Check(client.handshake=TWsHandshakeResult.Accepted,'accepted');
    if client.handshake=TWsHandshakeResult.Accepted then begin
      Check(WsWaitMessage(client,msg) and (msg.Text='echo:early'),'early frame processed');
      client.session.SendText('close');
      WsWaitClosed(client);
      WsWaitMessage(client,msg,300);
      Check((client.session.state=TWsState.Closed) and (client.session.closeCode=WS_CLOSE_NORMAL) and
        (client.session.closeReason='bye'),'client got Close 1000 bye');
      Check(gWsClosed and (gWsCloseCode=WS_CLOSE_NORMAL),'onWsClose after the echo');
    end;
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestWsKeepalive;
var
  client:TWsTestClient;
  ws:TWsSession;
  deadline:int64;
begin
  StartTest('WebSocket: keepalive');
  client:=WsConnect('/ws?token=secret','','');
  try
    ws:=gServer.WebSocket(gWsHandle);
    Check((ws<>nil) and (ws.pingInterval=30000),'default ping interval');
    if ws<>nil then begin
      ws.pingInterval:=100;
      ws.pongTimeout:=300;
      // the client answers pings: alive
      deadline:=CoreTime.Ticks+700;
      while CoreTime.Ticks<deadline do PumpBoth(client);
      Check(not gWsClosed and gServer.IsAlive(gWsHandle),'alive while the client answers');
      // the client stops reading: no pong
      WsWaitClosed(client,2000,false);
      Check(gWsClosed and (gWsCloseCode=WS_CLOSE_ABNORMAL) and (gWsCloseReason='No answer to Ping'),
        'dropped after pongTimeout: '+gWsCloseReason);
    end;
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestWsSendQueue;
var
  client:TWsTestClient;
  block:ByteArray;
  i:integer;
begin
  StartTest('WebSocket: a peer that doesn''t read is dropped');
  gServer.wsMaxSendQueue:=256*1024;
  client:=WsConnect('/ws?token=secret','','');
  try
    SetLength(block,60000);
    i:=0;
    // the client doesn't read: kernel buffers fill, then the send queue
    while not gWsClosed and (i<2000) do begin
      gServer.WsSend(gWsHandle,block);
      Check(gWsClosed or (gServer.WsPendingBytes(gWsHandle)<=256*1024+70000),'pending bytes bounded');
      gServer.Poll;
      inc(i);
    end;
    Check(gWsClosed and (gWsCloseCode=WS_CLOSE_ABNORMAL) and (gWsCloseReason='Send queue overflow'),
      'dropped on overflow after '+IntToStr(i)+' blocks: '+gWsCloseReason);
    PumpBoth(nil);
    Check(not gServer.IsAlive(gWsHandle),'released');
  finally
    gServer.wsMaxSendQueue:=1 shl 20;
    client.Free;
  end;
  EndTest;
end;

procedure TestWsLoginDeadline;
var
  client:TWsTestClient;
  msg:TWsMessage;
  deadline:int64;
begin
  StartTest('WebSocket: login deadline');
  client:=WsConnect('/wsopen','','');
  try
    Check(client.handshake=TWsHandshakeResult.Accepted,'accepted');
    WsWaitClosed(client,3000);
    Check(gWsClosed and (gWsCloseCode=WS_CLOSE_POLICY) and (gWsCloseReason='Timeout'),
      'no login: closed with 1008 Timeout');
  finally
    client.Free;
  end;
  client:=WsConnect('/wsopen','','');
  try
    if client.handshake=TWsHandshakeResult.Accepted then begin
      client.session.SendText('login secret');
      Check(WsWaitMessage(client,msg) and (msg.Text='ok'),'login');
      deadline:=CoreTime.Ticks+900;
      while CoreTime.Ticks<deadline do PumpBoth(client);
      Check(not gWsClosed and gServer.IsAlive(gWsHandle),'deadline cancelled by the login');
    end else
      Check(false,'not accepted');
  finally
    client.Free;
  end;
  client:=WsConnect('/wsopen','','');
  try
    if client.handshake=TWsHandshakeResult.Accepted then begin
      Sleep(700); // past the deadline while the server isn't polled
      client.session.SendText('login secret');
      client.Pump(false);
      Sleep(50);  // the login is waiting in the server's socket when it polls
      WsWaitClosed(client);
      Check(gWsClosed and (gWsCloseCode=WS_CLOSE_POLICY) and (gWsCloseReason='Timeout'),
        'a late login doesn''t cancel the deadline: '+gWsCloseReason);
      Check(not WsWaitMessage(client,msg,300),'the late login is not delivered');
    end else
      Check(false,'not accepted');
  finally
    client.Free;
  end;
  EndTest;
end;

// ---------------------------------------------------------------------------
//  TWsClient against the server
// ---------------------------------------------------------------------------
var
  gClientLog:TClientLog;

function WsUrl(const path:String8):String8;
begin
  result:='ws://127.0.0.1:'+IntToStr(SERVER_PORT)+path;
end;

procedure ResetWsGlobals;
begin
  gWsHandle:=0;
  gWsClosed:=false;
  gWsCloseCount:=0;
  gWsCloseCode:=0;
  gWsCloseReason:='';
end;

function NewClient:TWsClient;
begin
  ResetWsGlobals;
  gClientLog.Reset;
  result:=TWsClient.Create;
  result.onOpen:=gClientLog.OnOpen;
  result.onMessage:=gClientLog.OnMessage;
  result.onClose:=gClientLog.OnClose;
end;

procedure PumpClient(client:TWsClient);
begin
  gServer.Poll;
  client.Poll;
  Sleep(1);
end;

// Pump until the client reaches the state or the time is out
function WaitState(client:TWsClient;st:TWsClientState;timeoutMs:integer=3000):boolean;
var deadline:int64;
begin
  deadline:=CoreTime.Ticks+timeoutMs;
  while (client.state<>st) and (CoreTime.Ticks<deadline) do PumpClient(client);
  result:=client.state=st;
end;

// Pump until the event log contains the text or the time is out
function WaitLog(client:TWsClient;const text:String8;timeoutMs:integer=3000):boolean;
var deadline:int64;
begin
  deadline:=CoreTime.Ticks+timeoutMs;
  while not gClientLog.log.Contains(text) and (CoreTime.Ticks<deadline) do PumpClient(client);
  result:=gClientLog.log.Contains(text);
end;

// Polled mode: pump until Receive gives a message or the time is out
function WaitReceive(client:TWsClient;out msg:TWsMessage;timeoutMs:integer=3000):boolean;
var deadline:int64;
begin
  deadline:=CoreTime.Ticks+timeoutMs;
  repeat
    if client.Receive(msg) then exit(true);
    PumpClient(client);
  until CoreTime.Ticks>=deadline;
  result:=false;
end;

procedure PumpFor(client:TWsClient;ms:integer);
var deadline:int64;
begin
  deadline:=CoreTime.Ticks+ms;
  while CoreTime.Ticks<deadline do PumpClient(client);
end;

procedure TestWsClientEcho;
var
  client:TWsClient;
  wb:TWriteBuffer;
  buf:TBuffer;
  handle:THttpReqHandle;
begin
  StartTest('WsClient: connect, echo, client-initiated close');
  client:=NewClient;
  try
    Check(client.state=TWsClientState.Idle,'idle');
    client.Connect(WsUrl('/ws'),'chat, game.v1','Cookie: session=secret'#13#10);
    Check(client.state=TWsClientState.Connecting,'connecting');
    Check(WaitState(client,TWsClientState.Open),'open: '+client.closeReason);
    Check((gClientLog.log='open;') and (client.httpStatus=101) and (client.protocol='game.v1'),
      'onOpen, 101, the selected subprotocol: '+gClientLog.log);
    Check((client.Session<>nil) and (client.url=WsUrl('/ws')),'session and url');
    handle:=gWsHandle;
    client.SendText('hello');
    Check(WaitLog(client,'msg:echo:hello;'),'text echo: '+gClientLog.log);
    wb.Init(16);
    wb.WriteInt(12345);
    wb.WriteStr('abc');
    client.Send(wb);
    Check(WaitLog(client,'bin:'+IntToStr(wb.position)+';'),'binary echo from TWriteBuffer: '+gClientLog.log);
    buf.CreateFrom(gClientLog.lastBinary);
    Check((buf.ReadInt=12345) and (buf.ReadString='abc'),'binary content');
    client.Close(WS_CLOSE_NORMAL,'done');
    Check(client.state=TWsClientState.Closing,'closing at once');
    client.SendText('ignored'); // not Open: dropped
    Check(WaitState(client,TWsClientState.Closed),'closed');
    Check((gClientLog.closes=1) and (client.closeCode=WS_CLOSE_NORMAL) and (client.closeReason='done'),
      'onClose with our code and reason: '+gClientLog.log);
    PumpFor(client,200);
    Check(gWsClosed and (gWsCloseCode=WS_CLOSE_NORMAL) and (gWsCloseReason='done'),'server saw our close');
    Check(not gServer.IsAlive(handle),'server released the connection');
    Check((gClientLog.closes=1) and (gClientLog.opens=1) and (client.PendingBytes=0),'events once');
  finally
    client.Free;
  end;
  EndTest;

  StartTest('WsClient: server-initiated close, lost connection');
  client:=NewClient;
  try
    client.Connect(WsUrl('/ws?token=secret'));
    Check(WaitState(client,TWsClientState.Open) and (client.protocol=''),'open without a subprotocol');
    client.SendText('a');
    client.SendText('close'); // the router answers with WsClose(1000,'bye')
    Check(WaitState(client,TWsClientState.Closed),'closed');
    Check(gClientLog.log='open;msg:echo:a;close:1000 bye;','messages first, then the close: '+gClientLog.log);
    PumpFor(client,200);
    Check(gClientLog.closes=1,'onClose once');
  finally
    client.Free;
  end;
  client:=NewClient;
  try
    client.Connect(WsUrl('/ws?token=secret'));
    if WaitState(client,TWsClientState.Open) then begin
      gServer.Close(gWsHandle); // TCP dropped without a close handshake
      Check(WaitState(client,TWsClientState.Closed),'closed');
      Check((client.closeCode=WS_CLOSE_ABNORMAL) and (gClientLog.closes=1),'1006: '+gClientLog.log);
    end else
      Check(false,'not open');
  finally
    client.Free;
  end;
  EndTest;
end;

// Let the server answer while the client doesn't read: the answer arrives in one batch
procedure PumpServerOnly(ms:integer);
var deadline:int64;
begin
  deadline:=CoreTime.Ticks+ms;
  while CoreTime.Ticks<deadline do begin
    gServer.Poll;
    Sleep(1);
  end;
end;

procedure TestWsClientOneByOne;
var
  client:TWsClient;
begin
  StartTest('WsClient: one message at a time');
  // the handler raises the limit: it applies to the next message of the same batch
  client:=NewClient;
  try
    client.maxMessageSize:=1000;
    client.Connect(WsUrl('/ws?token=secret'));
    if WaitState(client,TWsClientState.Open) then begin
      gClientLog.raiseOnText:='one';
      client.SendText('burst');
      client.Poll;
      PumpServerOnly(50);
      Check(WaitLog(client,'msg:three;') and (gClientLog.log='open;msg:one;text:5000;msg:three;'),
        'a limit raised by the handler: '+gClientLog.log);
      Check(client.state=TWsClientState.Open,'still open');
    end else
      Check(false,'not open');
  finally
    client.Free;
  end;
  // Close from the handler: the rest of the batch is not delivered
  client:=NewClient;
  try
    client.Connect(WsUrl('/ws?token=secret'));
    if WaitState(client,TWsClientState.Open) then begin
      gClientLog.closeOnText:='one';
      client.SendText('burst');
      client.Poll;
      PumpServerOnly(50);
      Check(WaitState(client,TWsClientState.Closed),'closed');
      PumpFor(client,100);
      Check(gClientLog.log='open;msg:one;close:1000 ;','nothing after Close: '+gClientLog.log);
    end else
      Check(false,'not open');
  finally
    client.Free;
  end;
  // messages, the server's Close and the lost TCP in one batch: all delivered, the code kept
  client:=NewClient;
  try
    client.Connect(WsUrl('/ws?token=secret'));
    if WaitState(client,TWsClientState.Open) then begin
      client.SendText('burstclose');
      client.Poll;
      PumpServerOnly(50);
      gServer.Close(gWsHandle);
      PumpServerOnly(20);
      Check(WaitState(client,TWsClientState.Closed),'closed');
      Check(gClientLog.log='open;msg:one;msg:two;close:1000 bye;','all before the loss: '+gClientLog.log);
    end else
      Check(false,'not open');
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestWsClientFailures;
var
  client:TWsClient;
  msg:TWsMessage;
  bad:String8;
  raised:boolean;
const
  BAD_URLS:array[0..9] of String8=('wss://127.0.0.1/','http://127.0.0.1/','ws://','ws://:80/',
    'ws://h:0/','ws://h:99999/','ws://h:8x/','ws://user@h/','ws://[::1]/','ws://h/a b');
begin
  StartTest('WsClient: refused upgrade, no answer, no server');
  client:=NewClient;
  try
    client.Connect(WsUrl('/ws')); // no credentials
    Check(WaitState(client,TWsClientState.Closed),'closed');
    Check((gClientLog.opens=0) and (gClientLog.closes=1) and (client.closeCode=WS_CLOSE_ABNORMAL) and
      (client.httpStatus=403),'403: '+gClientLog.log);
  finally
    client.Free;
  end;
  client:=NewClient;
  try
    client.connectTimeout:=300;
    client.Connect(WsUrl('/defer')); // the server parks the request: no answer
    Check(WaitState(client,TWsClientState.Closed,2000),'closed');
    Check((client.closeCode=WS_CLOSE_ABNORMAL) and (client.httpStatus=0) and
      (client.closeReason='No answer to the upgrade request'),'timeout: '+gClientLog.log);
  finally
    client.Free;
  end;
  client:=NewClient;
  try
    client.connectTimeout:=5000;
    client.Connect('ws://127.0.0.1:'+IntToStr(SERVER_PORT+1)+'/'); // nobody listens
    Check(WaitState(client,TWsClientState.Closed,6000),'closed');
    Check((gClientLog.opens=0) and (gClientLog.closes=1) and (client.closeCode=WS_CLOSE_ABNORMAL) and
      (client.httpStatus=0),'refused: '+gClientLog.log);
  finally
    client.Free;
  end;
  EndTest;

  StartTest('WsClient: malformed URLs');
  client:=NewClient;
  try
    for bad in BAD_URLS do begin
      raised:=false;
      try
        client.Connect(bad);
      except
        on e:EError do raised:=true;
      end;
      Check(raised and (client.state=TWsClientState.Idle),'rejected: '+bad);
    end;
    // a query without a path and an explicit default port are fine
    client.Connect('ws://127.0.0.1:'+IntToStr(SERVER_PORT)+'?token=secret');
    Check(WaitState(client,TWsClientState.Open),'ws://host:port?query reaches / with the query');
    client.Close;
    WaitState(client,TWsClientState.Closed);
  finally
    client.Free;
  end;
  EndTest;

  StartTest('WsClient: reconnect from onClose, polled receive');
  client:=NewClient;
  try
    gClientLog.reconnectUrl:=WsUrl('/ws?token=secret');
    client.Connect(WsUrl('/ws')); // refused, onClose reconnects with the token
    Check(WaitState(client,TWsClientState.Open),'open after the reconnect');
    Check((gClientLog.closes=1) and (gClientLog.opens=1) and (client.httpStatus=101),
      'one close, one open: '+gClientLog.log);
    client.onMessage:=nil; // polled mode
    client.SendText('poll');
    Check(WaitReceive(client,msg) and (msg.Text='echo:poll'),'Receive without onMessage');
    Check(not gClientLog.log.Contains('poll'),'no onMessage');
    client.Close;
    Check(WaitState(client,TWsClientState.Closed) and (gClientLog.closes=2),'closed again');
    // and a plain reconnect after Closed
    client.Connect(WsUrl('/ws?token=secret'));
    Check(WaitState(client,TWsClientState.Open) and (gClientLog.opens=2),'reconnected');
    Check((client.closeCode=0) and (client.closeReason=''),'close info reset by Connect');
  finally
    client.Free; // while open: no events
  end;
  Check(gClientLog.closes=2,'no onClose from Free');
  EndTest;
end;

procedure TestRealIP(server:THttpServer);
var
  st,body,ip6a:String8;
begin
  StartTest('Client address behind a local proxy');
  if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 10.1.2.3'#13#10#13#10,
      st,body,3000,false) then
    Check(body='127.0.0.1 127.0.0.1','header ignored while realIPHeader is off: '+body)
  else
    Check(false,'no response');
  server.realIPHeader:='X-Real-IP';
  try
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 10.1.2.3'#13#10#13#10,
        st,body,3000,false) then
      Check(body='10.1.2.3 10.1.2.3','client address from the header: '+body)
    else
      Check(false,'no response');
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 10.1.2.300'#13#10#13#10,
        st,body,3000,false) then
      Check(body='127.0.0.1 127.0.0.1','invalid header ignored: '+body)
    else
      Check(false,'no response');
    Check(server.IPPenalty(Conv.ToIp('10.1.2.3'))>0,'the penalty goes to the client');
    // IPv6 clients: a pseudo address per /64 network
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 2001:db8:1:2::1'#13#10#13#10,
        st,body,3000,false) then begin
      ip6a:=copy(body,1,body.IndexOf(' ')-1);
      Check((Conv.ToIp(ip6a) and $FF)>=240,'IPv6 client: a pseudo address in 240/4, got '+body);
    end else
      Check(false,'no response');
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 2001:DB8:1:2:a:b:c:d'#13#10#13#10,
        st,body,3000,false) then
      Check(copy(body,1,body.IndexOf(' ')-1)=ip6a,'same /64, same address: '+body)
    else
      Check(false,'no response');
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 2001:db8:1:3::1'#13#10#13#10,
        st,body,3000,false) then
      Check(copy(body,1,body.IndexOf(' ')-1)<>ip6a,'another /64, another address: '+body)
    else
      Check(false,'no response');
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: ::ffff:10.1.2.3'#13#10#13#10,
        st,body,3000,false) then
      Check(body='10.1.2.3 10.1.2.3','IPv4-mapped: '+body)
    else
      Check(false,'no response');
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 2001::1::2'#13#10#13#10,
        st,body,3000,false) then
      Check(body='127.0.0.1 127.0.0.1','invalid IPv6 ignored: '+body)
    else
      Check(false,'no response');
    // the proxy itself is never refused: its clients are judged by their own address
    server.PenalizeIP(Conv.ToIp('127.0.0.1'),1000);
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 10.1.2.3'#13#10#13#10,
        st,body,3000,false) then
      Check(body='10.1.2.3 10.1.2.3','proxy with a penalty still accepted: '+body)
    else
      Check(false,'proxy refused');
    server.PenalizeIP(Conv.ToIp('127.0.0.1'),-100000);
    server.PenalizeIP(Conv.ToIp('10.9.9.9'),1000);
    if DoRequest(server,'GET /ip HTTP/1.1'#13#10'Host: x'#13#10'X-Real-IP: 10.9.9.9'#13#10#13#10,
        st,body,3000,false) then
      Check(st.Contains('429'),'banned client behind the proxy: 429, got '+st)
    else
      Check(false,'no response');
  finally
    server.realIPHeader:='';
  end;
  EndTest;
end;

procedure TestCloseAfterFlush(server:THttpServer);
const
  requests:String8='GET /big HTTP/1.1'#13#10'Host: x'#13#10#13#10+
    'GET /big HTTP/1.1'#13#10'Host: x'#13#10'Connection: close'#13#10#13#10;
var
  client:TCollectClient;
  wb:TBuffer;
  deadline:int64;
  st,body1,body2,rest,all:String8;
  p:integer;
begin
  StartTest('Connection: close waits for the response to go out');
  // two pipelined requests: the first response fills the socket buffers, so the second one
  // (with Connection: close) waits in the server's send queue when the close is decided
  client:=TCollectClient.Create;
  try
    client.Connect('127.0.0.1:'+IntToStr(SERVER_PORT),-1);
    deadline:=CoreTime.Ticks+3000;
    while not client.connected and not client.disconnected and (CoreTime.Ticks<deadline) do begin
      server.Poll;
      client.Poll;
      Sleep(1);
    end;
    wb.CreateFrom(requests);
    client.SendData(wb);
    deadline:=CoreTime.Ticks+15000;
    while client.connected and not client.disconnected and (CoreTime.Ticks<deadline) do begin
      server.Poll;
      client.Poll;
      Sleep(0);
    end;
    Check(client.disconnected,'the server closed the connection');
    body2:='';
    all:=client.response;
    if ResponseComplete(all,st,body1) then begin
      p:=all.IndexOf(#13#10#13#10)+4+length(body1);
      rest:=copy(all,p,length(all));
      ResponseComplete(rest,st,body2);
    end;
    Check((length(body1)=BIG_SIZE) and (length(body2)=BIG_SIZE),
      'both bodies whole: received '+IntToStr(length(all))+' bytes');
  finally
    client.Free;
  end;
  EndTest;
end;

procedure TestWsServerShutdown;
var
  server2,saved:THttpServer;
  client:TWsTestClient;
  router2:TRouter;
  msg:TWsMessage;
  deadline:int64;
begin
  StartTest('WebSocket: server shutdown sends 1001');
  saved:=gServer;
  router2:=TRouter.Create;
  server2:=THttpServer.Create(SERVER_PORT+1);
  client:=nil;
  try
    server2.onRequest:=router2.OnRequest;
    server2.onWsMessage:=router2.OnWsMessage;
    server2.onWsClose:=router2.OnWsClose;
    gServer:=server2;
    client:=TWsTestClient.Create;
    client.Connect('127.0.0.1:'+IntToStr(SERVER_PORT+1),-1);
    deadline:=CoreTime.Ticks+3000;
    while not client.connected and (CoreTime.Ticks<deadline) do PumpBoth(client);
    client.key:=WsNewClientKey;
    client.SendRaw(WsClientRequest('127.0.0.1','/ws?token=secret',client.key));
    while (client.handshake=TWsHandshakeResult.NeedMore) and (CoreTime.Ticks<deadline) do PumpBoth(client);
    Check(client.handshake=TWsHandshakeResult.Accepted,'accepted');
    gWsClosed:=false;
    FreeAndNil(server2);
    Check(not gWsClosed,'no onWsClose while destroying');
    deadline:=CoreTime.Ticks+2000;
    while (client.session<>nil) and (client.session.state<>TWsState.Closed) and
      (CoreTime.Ticks<deadline) do begin
      client.Pump;
      client.session.Receive(msg);
      Sleep(1);
    end;
    Check((client.session<>nil) and (client.session.closeCode=WS_CLOSE_GOING_AWAY),'client got 1001');
  finally
    gServer:=saved;
    server2.Free;
    client.Free;
    router2.Free;
  end;
  EndTest;
end;

var
  router:TRouter;
  server:THttpServer;

begin
  writeln('=== HTTP Server Tests ===');
  writeln;
  router:=TRouter.Create;
  gClientLog:=TClientLog.Create;
  server:=nil;
  try
    server:=THttpServer.Create(SERVER_PORT);  // loopback only
    server.onRequest:=router.OnRequest;
    server.onDeferExpired:=router.OnDeferExpired;
    server.onWsMessage:=router.OnWsMessage;
    server.onWsClose:=router.OnWsClose;
    gServer:=server;

    TestGetQuery(server);
    TestCompression(server);
    TestPostUrlEncoded(server);
    TestPostRawBody(server);
    TestDeferredLongPoll(server);
    TestKeepAliveHandles(server);
    TestDeferExpiry(server);
    TestNotFound(server);
    TestWsEcho;
    TestWsAuth;
    TestWsServerClose;
    TestWsKeepalive;
    TestWsSendQueue;
    TestWsLoginDeadline;
    TestWsClientEcho;
    TestWsClientOneByOne;
    TestWsClientFailures;
    TestRealIP(server);
    TestCloseAfterFlush(server);
    TestWsServerShutdown;

    writeln;
    if testsFailed=0 then
      writeln('All ',testsTotal,' tests passed!')
    else begin
      writeln(testsFailed,' of ',testsTotal,' tests FAILED');
      ExitCode:=1;
    end;
  except
    on e:Exception do begin
      writeln('Error: ',e.Message);
      ExitCode:=255;
    end;
  end;
  server.Free;
  router.Free;
  gClientLog.Free;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
