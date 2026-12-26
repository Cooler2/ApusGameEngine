// Minimal self-hosted HTTP/1.1 server over Apus.TCP, with WebSocket upgrade (Apus.WebSocket).

// Copyright (C) 2026 Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.HttpServer;
interface
uses Apus.Core, Apus.Types, Apus.TCP, Apus.HashMaps, Apus.WebSocket;

type
  THttpReqHandle = type uint64; // opaque: identifies one request, or its upgraded WebSocket
  THttpCompress  = (csNone,csAuto,csForce);  // deflate if accepted: only when smaller (Auto) or always (Force)

  // Internal (exposed only because they are fields of THttpServer):
  TConnSlot=record       // stable connection registry slot (survives TCP array compaction)
    conn:TObject;         // THttpConn occupying this slot (nil if free)
    generation:cardinal;  // advanced for each request, even on a reused connection
    active:boolean;
  end;
  TIPRec=record          // per-IP penalty with lazy time decay
    penalty:integer;
    tick:int64;           // CoreTime.Ticks of last update
  end;

  THttpServer = class; // forward

  // One HTTP transaction: the parsed request plus the means to respond.
  // Valid ONLY inside the onRequest handler. To respond later (long-poll), call
  // Defer and keep the Handle; the object itself must not be retained.
  THttpContext = class
    method:String8;       // 'GET' / 'POST'
    uri:String8;          // path, no leading '/', no query (e.g. '123-4-ab12cd')
    query:String8;        // raw query (after '?')
    contentType:String8;  // body Content-Type (lowercased)
    body:String8;         // raw request body (POST); custom framing parsed by caller
    remoteIP:cardinal;    // the client: TCP peer, or the realIPHeader value behind a local proxy
    country:String8;      // 2-letter code if GeoIP enabled, else ''
    function Param(name:String8):String8;   // GET query OR POST urlencoded/multipart, case-insensitive
    function HasParam(name:String8):boolean;
    function Cookie(name:String8):String8;
    // A repeated header gives all its values joined with ', ' (one list, as HTTP defines it)
    function Header(name:String8):String8;
    function HeaderCount(name:String8):integer; // how many times the header occurs
    function Handle:THttpReqHandle;
    // respond — choose EXACTLY one:
    procedure Respond(const body:String8;mime:String8='text/plain';
          cacheControl:String8='';compress:THttpCompress=csNone);
    procedure RespondError(status:String8);  // e.g. '404 Not Found'
    procedure Defer(timeoutMS:integer=0);    // park; respond later via server.Respond(Handle,...). 0=default
    // --- WebSocket upgrade (RFC 6455) ---
    // The handler decides whether this peer may upgrade at all (a session cookie, a token in
    // the query: browsers can't add headers to the upgrade request) and answers either with
    // AcceptWebSocket or with RespondError (e.g. '403 Forbidden').
    function IsWebSocket:boolean; // the request asks for an upgrade to WebSocket
    // Answer 101 and turn the connection into a WebSocket; Handle keeps identifying it.
    // protocol: '' or one of the offered Header('Sec-WebSocket-Protocol').
    // maxMessageSize: 0 - server.wsMaxMessageSize. For a peer that authenticates later, by its
    // first message, keep it small and raise it afterwards: server.WebSocket(Handle).maxMessageSize.
    // false: not a valid WebSocket request, the error status (400/405/426) is already sent;
    // a protocol the client didn't offer is a programmer error: logged, answered with 500.
    function AcceptWebSocket(const protocol:String8='';maxMessageSize:integer=0):boolean;
  private
    fServer:THttpServer;
    fHandle:THttpReqHandle;
    http11:boolean;       // the request line says HTTP/1.1
    parsed:boolean;
    parNames,parValues:Strings8;
    hdrNames,hdrValues:Strings8;
    cookieLine:String8;
    procedure Reset;
    procedure ParseParameters;
  end;

  THttpRequestEvent = procedure(ctx:THttpContext) of object;       // must call one of Respond/RespondError/Defer
  THttpDeferExpiredEvent = function(handle:THttpReqHandle):String8 of object; // body on timeout ('' => empty 200)
  THttpWsMessageEvent = procedure(handle:THttpReqHandle;const msg:TWsMessage) of object; // Text or Binary
  THttpWsCloseEvent = procedure(handle:THttpReqHandle;code:word;const reason:String8) of object;

  THttpServer = class
  private
    fTCP:TTCPServer;
    fSlots:array of TConnSlot;
    fActiveCount:integer;
    fGeoIP:boolean;
    fPenalties:THashMapNum<TIPRec>;
    fOnRequest:THttpRequestEvent;
    fOnDeferExpired:THttpDeferExpiredEvent;
    fDefaultDeferTimeout,fKeepAliveTimeout,fMaxRequestSize,fMaxConnections:integer;
    fBanThreshold,fRequestPenalty,fPenaltyDecayPerSec:integer;
    fOnWsMessage:THttpWsMessageEvent;
    fOnWsClose:THttpWsCloseEvent;
    fWsMaxMessageSize,fWsMaxSendQueue,fWsPingInterval:integer;
    fRealIPHeader:String8;
    fDestroying:boolean;
    procedure AcquireSlot(conn:TObject);
    procedure ReleaseSlot(slot:integer);
    function  ConnFromHandle(handle:THttpReqHandle):TObject;
    function  WsConn(handle:THttpReqHandle):TObject; // THttpConn of a live WebSocket or nil
    procedure IPPenaltyRec(ip:cardinal;out rec:TIPRec); // decayed penalty for ip
    function TrustsProxy(ip:cardinal):boolean; // realIPHeader is set and ip is a loopback address
  public
    constructor Create(port:word;bindAll:boolean=false);
    destructor Destroy; override;
    procedure Poll;                          // accept/read/dispatch/flush/expire deferred — call regularly
    procedure Respond(handle:THttpReqHandle;const body:String8;mime:String8='text/plain';
          cacheControl:String8='';compress:THttpCompress=csNone);  // complete a deferred request
    procedure RespondError(handle:THttpReqHandle;status:String8);
    function  IsAlive(handle:THttpReqHandle):boolean;
    procedure Close(handle:THttpReqHandle); // drop the connection (for a WebSocket - without Close)
    function  ConnectionCount:integer;      // WebSockets included
    // Client address of a live connection (as ctx.remoteIP of its last request), 0 if gone
    function  RemoteIP(handle:THttpReqHandle):cardinal;
    // --- IP penalty / DoS / brute-force protection ---
    procedure PenalizeIP(ip:cardinal;weight:integer); // raise an IP's penalty (auth failure, abuse)
    function  IPPenalty(ip:cardinal):integer;
    // --- optional GeoIP country (off by default) ---
    procedure EnableGeoIP(dbPath:String8='');  // resolve ctx.country at accept via Apus.GeoIP
    // --- WebSocket connections (see THttpContext.AcceptWebSocket) ---
    // A handle that is not a live WebSocket is ignored. Data goes out at once.
    procedure WsSend(handle:THttpReqHandle;data:pointer;size:integer); overload; // binary message
    procedure WsSend(handle:THttpReqHandle;const data:ByteArray); overload;
    procedure WsSend(handle:THttpReqHandle;const data:TWriteBuffer); overload; // what was written
    procedure WsSendText(handle:THttpReqHandle;const text:String8);
    // Close handshake; onWsClose follows when the peer answers or closeTimeout passes
    procedure WsClose(handle:THttpReqHandle;code:word=WS_CLOSE_NORMAL;const reason:String8='');
    // Close the WebSocket with 1008 'Timeout' unless the deadline is cancelled (ms=0) or
    // moved before ms pass: e.g. a login deadline for a peer authorized by its first message
    procedure WsSetDeadline(handle:THttpReqHandle;ms:integer);
    // The session for limits, keepalive, state and polled Receive; nil if not a live WebSocket.
    // Output it produces directly (Send, Ping) goes out at the next Poll.
    function  WebSocket(handle:THttpReqHandle):TWsSession;
    // Bytes produced for the peer but not yet accepted by the socket: throttle on it
    function  WsPendingBytes(handle:THttpReqHandle):integer;
    // Received Text/Binary messages, delivered from Poll. If not assigned, messages wait in the
    // session queue (WebSocket(handle).Receive, bounded by its maxQueuedBytes)
    property onWsMessage:THttpWsMessageEvent read fOnWsMessage write fOnWsMessage;
    // Once per accepted WebSocket when it ends for any reason: close handshake, protocol error
    // or limit (1002/1007/1008/1009), keepalive or close timeout, lost connection or overflowing
    // send queue (1006). The handle is still valid inside; not called while the server is
    // destroyed (it sends 1001 Going Away to every WebSocket then).
    property onWsClose:THttpWsCloseEvent read fOnWsClose write fOnWsClose;
    property wsMaxMessageSize:integer read fWsMaxMessageSize write fWsMaxMessageSize; // default 64 KB
    // A peer with more unsent bytes than this is dropped (it doesn't read); default 1 MB
    property wsMaxSendQueue:integer read fWsMaxSendQueue write fWsMaxSendQueue;
    // Keepalive Ping after this many ms of silence, 0 - off; default 30000. A WebSocket is not
    // subject to keepAliveTimeout: keepalive and the session's pongTimeout detect a dead peer
    property wsPingInterval:integer read fWsPingInterval write fWsPingInterval;
    property onRequest:THttpRequestEvent read fOnRequest write fOnRequest;
    property onDeferExpired:THttpDeferExpiredEvent read fOnDeferExpired write fOnDeferExpired;
    property defaultDeferTimeout:integer read fDefaultDeferTimeout write fDefaultDeferTimeout;  // ms
    property keepAliveTimeout:integer read fKeepAliveTimeout write fKeepAliveTimeout;           // ms
    property maxRequestSize:integer read fMaxRequestSize write fMaxRequestSize;
    property maxConnections:integer read fMaxConnections write fMaxConnections;                 // DoS cap
    property banThreshold:integer read fBanThreshold write fBanThreshold;     // reject new conns at/above this
    property requestPenalty:integer read fRequestPenalty write fRequestPenalty; // auto-added per request
    property penaltyDecayPerSec:integer read fPenaltyDecayPerSec write fPenaltyDecayPerSec;
    // Behind a reverse proxy on this machine: the header in which the proxy passes the client
    // address, e.g. 'X-Real-IP' (the proxy must set it, replacing whatever the client sent).
    // Trusted only on connections from a loopback address (127.x.x.x); there ctx.remoteIP,
    // the IP penalty, the ban (answered with 429) and GeoIP use the client address instead of
    // the proxy's, and the proxy itself is never refused at accept. An IPv6 client gets a
    // pseudo address in 240.0.0.0/4: a hash of its /64 network. '' - off (default)
    property realIPHeader:String8 read fRealIPHeader write fRealIPHeader;
  end;

implementation
uses SysUtils, Classes, {$IFDEF FPC}ZStream{$ELSE}System.ZLib{$ENDIF}, Apus.Strings, Apus.Conv, Apus.GeoIP, Apus.Log;

const
  CRLF=#13#10;
  HDR_END=#13#10#13#10;
  HTTP_CLOSE_LINGER=10000; // ms a closing connection may take to send out its last response

type
  // TCP-level endpoint for one HTTP connection: accumulates bytes, parses requests,
  // owns a reusable THttpContext, tracks an optional parked (deferred) response.
  THttpConn=class(TTCPServerUser)
    owner:THttpServer;
    slot:integer;          // index into owner.fSlots, -1 if not registered
    ctx:THttpContext;
    awaiting:boolean;      // a request was dispatched, response not yet sent
    resumeInput:boolean;  // a pipelined request is waiting behind a long poll
    deferred:boolean;      // parked long-poll
    deferDeadline:int64;
    wantClose:boolean;     // close after the current response is flushed
    closeDeadline:int64;   // wantClose: drop even if the response hasn't gone out by then
    clientIP:cardinal;     // remoteIP, or the realIPHeader value behind a local proxy
    keepAlive:boolean;
    lastActivity:int64;
    ws:TWsSession;         // not nil after the upgrade to WebSocket
    wsReported:boolean;    // onWsClose was called
    wsClosedAt:int64;      // when ws became Closed: its output gets closeTimeout to drain
    wsDeadline:int64;      // WsSetDeadline: close with 1008 at this time, 0 - none
    constructor Create; override;
    destructor Destroy; override;
    procedure onConnected; override;
    procedure onDataReceived(var buf:TBuffer); override;
    function  HandleValue:THttpReqHandle;
    procedure WriteRaw(const httpText:String8);
    procedure SendResponse(const body,mime,cacheControl:String8;compress:THttpCompress=csNone);
    procedure SendError(const status:String8;const extraHeaders:String8='');
    procedure WsFlush;     // session output to the socket; drops a peer that doesn't read
    procedure WsPump;      // deliver messages, flush, finish a closed WebSocket
    procedure WsReport;    // onWsClose, once
    procedure WsCheckDeadline(nowT:int64); // WsSetDeadline passed: close with 1008
    function  ProcessOne(const data:String8;out consumed:integer):boolean; // one request; false=incomplete
  end;

var
  // Set around fTCP.Poll so the parameterless TTCPServerUser.Create can find its owner.
  gActiveServer:THttpServer=nil;

// ============================================================================
//  Helpers
// ============================================================================
// Strict dotted IPv4 ('a.b.c.d', each 0..255) in the in_addr layout (first octet in the low byte)
function ParseIPv4(const st:String8;out ip:cardinal):boolean;
var
  i,octet,value,digits:integer;
begin
  result:=false;
  ip:=0;
  octet:=0; value:=0; digits:=0;
  for i:=1 to length(st)+1 do begin
    if (i<=length(st)) and (st[i] in ['0'..'9']) then begin
      value:=value*10+byte(st[i])-$30;
      inc(digits);
      if (digits>3) or (value>255) then exit;
      continue;
    end;
    if (i<=length(st)) and (st[i]<>'.') then exit;
    if (digits=0) or (octet>3) then exit;
    ip:=ip or (cardinal(value) shl (octet*8));
    inc(octet);
    value:=0; digits:=0;
  end;
  result:=octet=4;
end;

type
  TIPv6Groups=array[0..7] of word;

// IPv6 text form: 8 hex groups, one '::' may stand for a run of zero groups.
// Not supported (false): an embedded IPv4 tail other than ::ffff:a.b.c.d, a zone (%eth0)
function ParseIPv6(const st:String8;out groups:TIPv6Groups):boolean;
var
  i,n,k,gap,digits,shift:integer;
  value:cardinal;
begin
  result:=false;
  FillChar(groups,sizeof(groups),0);
  n:=0; gap:=-1; i:=1;
  if (length(st)>=2) and (st[1]=':') then begin
    if st[2]<>':' then exit;
    gap:=0; i:=3;
  end;
  while i<=length(st) do begin
    value:=0; digits:=0;
    while (i<=length(st)) and (digits<=4) and (st[i] in ['0'..'9','a'..'f','A'..'F']) do begin
      case st[i] of
        '0'..'9':value:=value*16+byte(st[i])-$30;
        'a'..'f':value:=value*16+byte(st[i])-$57;
        'A'..'F':value:=value*16+byte(st[i])-$37;
      end;
      inc(digits); inc(i);
    end;
    if (digits=0) or (digits>4) or (n=8) then exit;
    groups[n]:=value; inc(n);
    if i>length(st) then break;
    if st[i]<>':' then exit;
    inc(i);
    if i>length(st) then exit; // a trailing single ':'
    if st[i]=':' then begin
      if gap>=0 then exit;     // only one '::'
      gap:=n; inc(i);
    end;
  end;
  if gap<0 then exit(n=8);
  if n=8 then exit;            // '::' must stand for at least one group
  shift:=8-n;
  for k:=n-1 downto gap do groups[k+shift]:=groups[k];
  for k:=gap to gap+shift-1 do groups[k]:=0;
  result:=true;
end;

// The client address passed by the proxy. IPv4 as is; IPv6 (the API is IPv4-only) as a pseudo
// address in 240.0.0.0/4 (reserved, never a real client): a hash of its /64 network, the block
// one subscriber gets, so the per-IP penalty and ban work for IPv6 clients too
function ParseClientIP(const st:String8;out ip:cardinal):boolean;
var
  groups:TIPv6Groups;
  h:cardinal;
  k:integer;
begin
  if ParseIPv4(st,ip) then exit(true);
  // IPv4-mapped (a dual-stack listener): ::ffff:a.b.c.d
  if (length(st)>7) and copy(st,1,7).Same('::ffff:') and ParseIPv4(copy(st,8,length(st)),ip) then
    exit(true);
  result:=ParseIPv6(st,groups);
  if not result then exit;
  h:=2166136261; // FNV-1a over the /64 prefix
  for k:=0 to 3 do h:=cardinal((uint64(h xor groups[k])*16777619) and $FFFFFFFF);
  ip:=(h and $FFFFFF0F) or $F0; // first octet (the low byte) 240..255
end;

// Is protocol one of the comma-separated offered subprotocols (exact match)?
function ProtocolOffered(const offered,protocol:String8):boolean;
var
  list:Strings8;
  i:integer;
begin
  list:=offered.Split(',');
  for i:=0 to high(list) do
    if list[i].Trim=protocol then exit(true);
  result:=false;
end;

function StatusCode(const status:String8):String8;
begin // first token of e.g. '404 Not Found' / '200 OK'
  result:=status;
  if result.IndexOf(' ')>0 then result:=copy(result,1,result.IndexOf(' ')-1);
end;

// ============================================================================
//  THttpContext
// ============================================================================
procedure THttpContext.Reset;
begin
  method:=''; uri:=''; query:=''; contentType:=''; body:=''; country:='';
  remoteIP:=0;
  http11:=false;
  parsed:=false;
  SetLength(parNames,0); SetLength(parValues,0);
  SetLength(hdrNames,0); SetLength(hdrValues,0);
  cookieLine:='';
end;

function THttpContext.Handle:THttpReqHandle;
begin
  result:=fHandle;
end;

procedure THttpContext.ParseParameters;
var
  ct,boundary,partHdr,partData,st:String8;
  pairs,parts:Strings8;
  i,c,p:integer;
begin
  if parsed then exit;
  parsed:=true;
  SetLength(parNames,0); SetLength(parValues,0);
  // POST body parameters
  if method.Same('POST') then begin
    ct:=contentType;
    if ct.Contains('application/x-www-form-urlencoded') then begin
      // fall through: treat body like a query string below
      pairs:=body.Split('&');
      SetLength(parNames,length(pairs)); SetLength(parValues,length(pairs));
      for i:=0 to high(pairs) do begin
        p:=pairs[i].IndexOf('=');
        if p>0 then begin
          parNames[i]:=copy(pairs[i],1,p-1).UrlDecode;
          parValues[i]:=copy(pairs[i],p+1,length(pairs[i])).UrlDecode;
        end else begin
          parNames[i]:=pairs[i].UrlDecode;
          parValues[i]:='TRUE';
        end;
      end;
      exit;
    end;
    if ct.Contains('multipart/form-data') then begin
      p:=ct.IndexOf('boundary=');
      if p>0 then begin
        boundary:=copy(ct,p+9,length(ct));
        parts:=body.Split(boundary); // simple split; good enough for form values
        c:=0;
        SetLength(parNames,length(parts)); SetLength(parValues,length(parts));
        for i:=0 to high(parts) do begin
          p:=parts[i].IndexOf(HDR_END);
          if p=0 then continue;
          partHdr:=copy(parts[i],1,p-1);
          partData:=copy(parts[i],p+4,length(parts[i])-(p+4)-1); // drop trailing CRLF
          st:=partHdr.ToLower;
          p:=st.IndexOf('name="');
          if p=0 then continue;
          st:=copy(partHdr,p+6,250);
          p:=st.IndexOf('"');
          if p=0 then continue;
          SetLength(st,p-1);
          parNames[c]:=st;
          parValues[c]:=partData;
          inc(c);
        end;
        SetLength(parNames,c); SetLength(parValues,c);
      end;
      exit;
    end;
  end;
  // GET query (also used when POST had no recognised form encoding)
  if query<>'' then begin
    pairs:=query.Split('&');
    SetLength(parNames,length(pairs)); SetLength(parValues,length(pairs));
    for i:=0 to high(pairs) do begin
      p:=pairs[i].IndexOf('=');
      if p>0 then begin
        parNames[i]:=copy(pairs[i],1,p-1).UrlDecode;
        parValues[i]:=copy(pairs[i],p+1,length(pairs[i])).UrlDecode;
      end else begin
        parNames[i]:=pairs[i].UrlDecode;
        parValues[i]:='TRUE';
      end;
    end;
  end;
end;

function THttpContext.Param(name:String8):String8;
var i:integer;
begin
  result:='';
  ParseParameters;
  for i:=0 to high(parNames) do
    if parNames[i].Same(name) then begin
      result:=parValues[i];
      exit;
    end;
end;

function THttpContext.HasParam(name:String8):boolean;
var i:integer;
begin
  result:=false;
  ParseParameters;
  for i:=0 to high(parNames) do
    if parNames[i].Same(name) then begin
      result:=true;
      exit;
    end;
end;

function THttpContext.Header(name:String8):String8;
var
  i:integer;
  found:boolean;
begin
  result:='';
  found:=false;
  for i:=0 to high(hdrNames) do
    if hdrNames[i].Same(name) then begin
      if found then result:=result+', '+hdrValues[i]
        else result:=hdrValues[i];
      found:=true;
    end;
end;

function THttpContext.HeaderCount(name:String8):integer;
var i:integer;
begin
  result:=0;
  for i:=0 to high(hdrNames) do
    if hdrNames[i].Same(name) then inc(result);
end;

function THttpContext.Cookie(name:String8):String8;
var
  list:Strings8;
  i,p:integer;
begin
  result:='';
  list:=cookieLine.Split(';');
  for i:=0 to high(list) do begin
    p:=list[i].IndexOf('=');
    if p>0 then
      if copy(list[i],1,p-1).Trim.Same(name) then begin
        result:=copy(list[i],p+1,length(list[i])).Trim;
        exit;
      end;
  end;
end;

procedure THttpContext.Respond(const body:String8;mime:String8;cacheControl:String8;compress:THttpCompress);
begin
  fServer.Respond(fHandle,body,mime,cacheControl,compress);
end;

procedure THttpContext.RespondError(status:String8);
begin
  fServer.RespondError(fHandle,status);
end;

procedure THttpContext.Defer(timeoutMS:integer);
var
  c:THttpConn;
begin
  c:=THttpConn(fServer.ConnFromHandle(fHandle));
  if (c=nil) or not c.awaiting then exit; // already answered (or upgraded to WebSocket)
  if timeoutMS<=0 then timeoutMS:=fServer.fDefaultDeferTimeout;
  c.deferred:=true;
  c.deferDeadline:=CoreTime.Ticks+timeoutMS;
end;

function THttpContext.IsWebSocket:boolean;
begin
  result:=Header('Upgrade').Contains('websocket',true);
end;

function THttpContext.AcceptWebSocket(const protocol:String8;maxMessageSize:integer):boolean;
var
  c:THttpConn;
  key,error:String8;
begin
  result:=false;
  c:=THttpConn(fServer.ConnFromHandle(fHandle));
  if (c=nil) or not c.awaiting or c.deferred then exit; // already answered
  key:=Header('Sec-WebSocket-Key');
  if not WsCheckRequest(method,Header('Upgrade'),Header('Connection'),
      Header('Sec-WebSocket-Version'),key,error) then begin
    if error.StartsWith('426') then c.SendError(error,'Sec-WebSocket-Version: 13'+CRLF)
      else c.SendError(error);
    exit;
  end;
  // RFC 6455 4.2.1, 11.3: HTTP/1.1 with a Host; the key and the version come once (repeated,
  // Header joins them and the checks above already fail, but don't rely on that)
  if not http11 or (HeaderCount('Host')<>1) or (HeaderCount('Sec-WebSocket-Key')<>1) or
     (HeaderCount('Sec-WebSocket-Version')<>1) then begin
    c.SendError('400 Bad Request');
    exit;
  end;
  // only an offered subprotocol: the client must fail the connection on any other
  if (protocol<>'') and not ProtocolOffered(Header('Sec-WebSocket-Protocol'),protocol) then begin
    Log.Error('AcceptWebSocket: subprotocol "%s" was not offered',[protocol]);
    c.SendError('500 Internal Server Error');
    exit;
  end;
  c.WriteRaw(WsServerResponse(key,protocol));
  c.awaiting:=false;
  c.SetNoDelay; // small messages go out at once, not after Nagle's delay
  if maxMessageSize<=0 then maxMessageSize:=fServer.fWsMaxMessageSize;
  c.ws:=TWsSession.Create(TWsRole.Server,maxMessageSize);
  c.ws.pingInterval:=fServer.fWsPingInterval;
  result:=true;
end;

// ============================================================================
//  THttpConn
// ============================================================================
constructor THttpConn.Create;
begin
  inherited Create;
  slot:=-1;
  keepAlive:=true;
  ctx:=THttpContext.Create;
end;

destructor THttpConn.Destroy;
begin
  if ws<>nil then begin
    ws.ConnectionLost; // no-op if the session has already closed
    WsReport;          // before the slot is released: the handle is valid inside onWsClose
    FreeAndNil(ws);
  end;
  if (owner<>nil) and (slot>=0) then
    owner.ReleaseSlot(slot);
  FreeAndNil(ctx);
  inherited;
end;

procedure THttpConn.onConnected;
begin
  owner:=gActiveServer;
  if owner=nil then begin Disconnect; exit; end; // not pumped by a server? refuse
  lastActivity:=CoreTime.Ticks;
  if (owner.fMaxConnections>0) and (owner.ConnectionCount>=owner.fMaxConnections) then begin
    Disconnect; exit; // load cap
  end;
  // banned IP; not the local proxy: its address is shared by all its clients, they are
  // judged per request by their own address
  if not owner.TrustsProxy(remoteIP) and (owner.IPPenalty(remoteIP)>=owner.fBanThreshold) then begin
    Disconnect; exit;
  end;
  owner.AcquireSlot(self);
  ctx.fServer:=owner;
  clientIP:=remoteIP;
end;

function THttpConn.HandleValue:THttpReqHandle;
begin
  result:=(uint64(owner.fSlots[slot].generation) shl 32) or cardinal(slot);
end;

procedure THttpConn.WriteRaw(const httpText:String8);
var buf:TBuffer;
begin
  if httpText='' then exit;
  buf.CreateFrom(httpText);
  SendData(buf);
  lastActivity:=CoreTime.Ticks;
end;

// An explicit deflate preference takes precedence over a wildcard.
function AcceptsDeflate(const header:String8):boolean;
var
  entries,parts:Strings8;
  entry,coding,q:String8;
  i:integer;
  allowed:boolean;
begin
  result:=false;
  if header='' then exit;
  entries:=header.ToLower.Split(',');
  for entry in entries do begin
    parts:=entry.Split(';');
    if length(parts)=0 then continue;
    coding:=parts[0].Trim;
    if (coding<>'deflate') and (coding<>'*') then continue;
    allowed:=true;
    for i:=1 to high(parts) do begin
      q:=parts[i].Trim;
      if copy(q,1,2)='q=' then begin
        q:=copy(q,3,length(q)).Trim;
        allowed:=(q<>'0') and (q<>'0.') and (q<>'0.0') and (q<>'0.00') and (q<>'0.000');
      end;
    end;
    if coding='deflate' then exit(allowed);
    result:=allowed;
  end;
end;

function DeflateBody(const body:String8):String8;
var
  stream:TMemoryStream;
  encoder:TCompressionStream;
begin
  stream:=TMemoryStream.Create;
  try
    encoder:=TCompressionStream.Create(clDefault,stream);
    try
      encoder.WriteBuffer(body[1],length(body));
    finally
      encoder.Free;
    end;
    SetLength(result,stream.Size);
    move(stream.Memory^,result[1],stream.Size);
  finally
    stream.Free;
  end;
end;

procedure THttpConn.SendResponse(const body,mime,cacheControl:String8;compress:THttpCompress);
var
  m,cc,conn,resp,headers,payload,encoded:String8;
begin
  payload:=body;
  headers:='';
  if (compress<>csNone) and (body<>'') then begin
    headers:='Vary: Accept-Encoding'+CRLF;
    if AcceptsDeflate(ctx.Header('Accept-Encoding')) then begin
      encoded:=DeflateBody(body);
      if (compress=csForce) or (length(encoded)<length(body)) then begin
        payload:=encoded;
        headers:=headers+'Content-Encoding: deflate'+CRLF;
      end;
    end;
  end;
  m:=mime; if m='' then m:='text/plain';
  cc:=cacheControl; if cc='' then cc:='no-cache';
  if keepAlive then conn:='Keep-Alive' else conn:='Close';
  resp:='HTTP/1.1 200 OK'+CRLF+
              'Content-Type: '+m+'; charset=utf-8'+CRLF+
              'Access-Control-Allow-Origin: *'+CRLF+
              'Cache-Control: '+cc+CRLF+
              'Connection: '+conn+CRLF+
              headers+'Content-Length: '+Conv.ToStr(length(payload))+CRLF+CRLF+
              payload;
  WriteRaw(resp);
  awaiting:=false;
  deferred:=false;
  if not keepAlive then wantClose:=true;
end;

procedure THttpConn.SendError(const status:String8;const extraHeaders:String8);
var html,resp:String8;
begin
  html:='<h2>'+status+'</h2>';
  resp:='HTTP/1.1 '+status+CRLF+
              extraHeaders+
              'Access-Control-Allow-Origin: *'+CRLF+
              'Content-Type: text/html'+CRLF+
              'Connection: Close'+CRLF+
              'Content-Length: '+Conv.ToStr(length(html))+CRLF+CRLF+
              html;
  WriteRaw(resp);
  awaiting:=false;
  deferred:=false;
  wantClose:=true; // errors close the connection
end;

procedure THttpConn.WsFlush;
var
  data:ByteArray;
  buf:TBuffer;
begin
  if not ws.TakeOutput(data) or not Connected then exit;
  buf.Create(@data[0],length(data));
  SendData(buf);
  lastActivity:=CoreTime.Ticks;
  if Connected and (owner.fWsMaxSendQueue>0) and (SendQueueSize>owner.fWsMaxSendQueue) then begin
    ws.ConnectionLost('Send queue overflow'); // the peer doesn't read
    Disconnect;
  end;
end;

procedure THttpConn.WsPump;
var
  msg:TWsMessage;
begin
  if Assigned(owner.fOnWsMessage) then
    while ws.Receive(msg) do begin
      try
        owner.fOnWsMessage(HandleValue,msg);
      except
        on e:Exception do Log.Warn('HttpServer onWsMessage error: '+ExceptionMsg(e));
      end;
      if not Connected then exit; // the handler dropped it; Destroy reports the close
    end;
  WsFlush;
  if ws.state<>TWsState.Closed then exit;
  // messages received before the Close are delivered first, then the close is reported
  WsReport;
  if not Connected then exit;
  if wsClosedAt=0 then wsClosedAt:=CoreTime.Ticks;
  // the server drops TCP first (RFC 6455 7.1.1), once the Close frame is out
  if (SendQueueSize=0) or (CoreTime.Ticks-wsClosedAt>=ws.closeTimeout) then Disconnect;
end;

procedure THttpConn.WsCheckDeadline(nowT:int64);
begin
  if (wsDeadline>0) and (nowT>=wsDeadline) then begin
    wsDeadline:=0;
    ws.Close(WS_CLOSE_POLICY,'Timeout');
  end;
end;

procedure THttpConn.WsReport;
begin
  if wsReported then exit;
  wsReported:=true;
  if (owner=nil) or owner.fDestroying or not Assigned(owner.fOnWsClose) then exit;
  try
    owner.fOnWsClose(HandleValue,ws.closeCode,ws.closeReason);
  except
    on e:Exception do Log.Warn('HttpServer onWsClose error: '+ExceptionMsg(e));
  end;
end;

// Parse exactly one request from the front of data. Returns false if more bytes
// are needed (consumed=0). On success, fills ctx, dispatches onRequest and sets
// consumed to the number of bytes used by this request.
function THttpConn.ProcessOne(const data:String8;out consumed:integer):boolean;
var
  headEnd,bodyStart,contentLen,sp1,sp2,i,p:integer;
  head,reqLine,line,hname,hval,rawUri:String8;
  lines:Strings8;
begin
  result:=false; consumed:=0;
  headEnd:=data.IndexOf(HDR_END);
  if headEnd=0 then begin
    if length(data)>owner.fMaxRequestSize then SendError('413 Payload Too Large');
    exit; // headers not complete yet
  end;
  head:=copy(data,1,headEnd-1);
  bodyStart:=headEnd+4; // first body byte (1-based)

  lines:=head.Split(#10); // tolerate bare LF; CR is stripped below
  if length(lines)=0 then begin SendError('400 Bad Request'); consumed:=bodyStart-1; result:=true; exit; end;

  ctx.Reset;
  ctx.remoteIP:=remoteIP;
  // request line: METHOD SP URI SP HTTP/x.y
  reqLine:=lines[0]; if reqLine.EndsWith(#13) then SetLength(reqLine,length(reqLine)-1);
  sp1:=reqLine.IndexOf(' ');
  sp2:=reqLine.IndexOf(' ',sp1+1);
  if (sp1=0) or (sp2=0) then begin SendError('400 Bad Request'); consumed:=bodyStart-1; result:=true; exit; end;
  ctx.method:=copy(reqLine,1,sp1-1).ToUpper;
  ctx.http11:=copy(reqLine,sp2+1,length(reqLine))='HTTP/1.1';
  rawUri:=copy(reqLine,sp1+1,sp2-sp1-1);
  // split off query
  p:=rawUri.IndexOf('?');
  if p>0 then begin
    ctx.query:=copy(rawUri,p+1,length(rawUri));
    SetLength(rawUri,p-1);
  end;
  if rawUri.StartsWith('/') then rawUri:=copy(rawUri,2,length(rawUri));
  ctx.uri:=rawUri.UrlDecode;

  // headers
  keepAlive:=true; // HTTP/1.1 default
  contentLen:=0;
  SetLength(ctx.hdrNames,length(lines)); SetLength(ctx.hdrValues,length(lines));
  i:=0;
  for p:=1 to high(lines) do begin
    line:=lines[p]; if line.EndsWith(#13) then SetLength(line,length(line)-1);
    if line='' then continue;
    sp1:=line.IndexOf(':');
    if sp1=0 then continue;
    hname:=copy(line,1,sp1-1).Trim;
    hval:=copy(line,sp1+1,length(line)).Trim;
    ctx.hdrNames[i]:=hname; ctx.hdrValues[i]:=hval; inc(i);
    if hname.Same('Content-Length') then contentLen:=hval.ToInteger
    else if hname.Same('Content-Type') then ctx.contentType:=hval.ToLower
    else if hname.Same('Cookie') then ctx.cookieLine:=hval
    else if hname.Same('Connection') then
      if hval.Contains('close',true) then keepAlive:=false;
  end;
  SetLength(ctx.hdrNames,i); SetLength(ctx.hdrValues,i);
  // the client address behind a reverse proxy on this machine
  clientIP:=remoteIP;
  if owner.TrustsProxy(remoteIP) then
    if not ParseClientIP(ctx.Header(owner.fRealIPHeader),clientIP) then clientIP:=remoteIP;
  ctx.remoteIP:=clientIP;

  if contentLen<0 then contentLen:=0;
  if (contentLen>owner.fMaxRequestSize) or (bodyStart-1+contentLen>owner.fMaxRequestSize) then begin
    SendError('413 Payload Too Large'); consumed:=bodyStart-1; result:=true; exit;
  end;
  // need the whole body present
  if length(data)<bodyStart-1+contentLen then exit; // incomplete body

  if contentLen>0 then ctx.body:=copy(data,bodyStart,contentLen);
  consumed:=bodyStart-1+contentLen;
  result:=true;

  // a proxied client can't be refused at accept (the TCP peer is the proxy): refuse here
  if (clientIP<>remoteIP) and (owner.IPPenalty(clientIP)>=owner.fBanThreshold) then begin
    SendError('429 Too Many Requests');
    exit;
  end;

  // resolve country lazily here (cheap, only when GeoIP enabled)
  if owner.fGeoIP then ctx.country:=GetCountryByIP(clientIP);

  // dispatch
  // A late reply must not satisfy the next request on this keep-alive connection.
  with owner.fSlots[slot] do
    if generation=high(cardinal) then generation:=1 else inc(generation);
  ctx.fHandle:=HandleValue;
  awaiting:=true;
  deferred:=false;
  owner.PenalizeIP(clientIP,owner.fRequestPenalty); // rate limiting
  if Assigned(owner.fOnRequest) then begin
    try
      owner.fOnRequest(ctx);
    except
      on e:Exception do begin
        Log.Warn('HttpServer onRequest error: '+ExceptionMsg(e));
        if awaiting then SendError('500 Internal Server Error');
      end;
    end;
  end;
  // handler that neither responded nor deferred: send empty 200 to keep protocol sane
  if awaiting and not deferred then SendResponse('','text/plain','');
end;

procedure THttpConn.onDataReceived(var buf:TBuffer);
var
  whole,chunk:String8;
  offset,consumed,left:integer;
begin
  lastActivity:=CoreTime.Ticks;
  if ws<>nil then begin
    // a deadline that has passed closes before anything new is delivered: a late login
    // can't cancel it (after our Close data messages are dropped)
    WsCheckDeadline(lastActivity);
    // With onWsMessage: one message at a time, each delivered before the next is parsed,
    // so a limit the handler raises (after a login) applies to the next message already,
    // and the receive queue never holds more than one.
    // Complete frames are consumed, a partial one stays buffered by the TCP layer:
    // at most maxMessageSize+WS_MAX_FRAME_HEADER bytes, a longer frame fails on its header
    repeat
      left:=buf.BytesLeft;
      ws.Feed(buf,Assigned(owner.fOnWsMessage));
      WsPump;
      if not Connected then exit; // dropped: Destroy reports the close
    until (buf.BytesLeft=0) or (buf.BytesLeft=left);
    exit;
  end;
  if wantClose then begin // closing after the last response: whatever comes is dropped
    buf.Skip(buf.BytesLeft);
    exit;
  end;
  if deferred then begin
    // Keep the unread tail in TCP until the outstanding response has gone out.
    resumeInput:=true;
    if buf.BytesLeft>owner.fMaxRequestSize then Disconnect;
    exit;
  end;
  resumeInput:=false;
  if buf.size<=0 then exit;
  SetLength(whole,buf.size);
  move(buf.data^,whole[1],buf.size);
  offset:=0;
  while offset<length(whole) do begin
    chunk:=copy(whole,offset+1,length(whole)-offset);
    if not ProcessOne(chunk,consumed) then break; // incomplete: keep bytes for next read
    inc(offset,consumed);
    if wantClose or deferred or (ws<>nil) then break; // stop pipelining on close/long-poll/upgrade
  end;
  if deferred and (offset<buf.size) then resumeInput:=true;
  if offset>0 then buf.Skip(offset); // consume processed bytes; remainder stays buffered
  if wantClose then buf.Skip(buf.BytesLeft);
  if (ws<>nil) and (buf.BytesLeft>0) then begin // frames right behind the upgrade request
    ws.Feed(buf);
    WsPump;
  end;
end;

// ============================================================================
//  THttpServer
// ============================================================================
constructor THttpServer.Create(port:word;bindAll:boolean=false);
begin
  fDefaultDeferTimeout:=20000;
  fKeepAliveTimeout:=30000;
  fMaxRequestSize:=1 shl 20; // 1 MB
  fMaxConnections:=4096;
  fBanThreshold:=100;
  fRequestPenalty:=1;
  fPenaltyDecayPerSec:=10;
  fWsMaxMessageSize:=64*1024;
  fWsMaxSendQueue:=1 shl 20;
  fWsPingInterval:=30000;
  fActiveCount:=0;
  fGeoIP:=false;
  fPenalties.Init(64);
  fTCP:=TTCPServer.Create(port,THttpConn,bindAll);
end;

destructor THttpServer.Destroy;
var
  i:integer;
  c:THttpConn;
begin
  fDestroying:=true;
  // WebSockets get 1001 Going Away; best effort: what the socket doesn't take now is lost
  for i:=0 to high(fSlots) do begin
    if not fSlots[i].active then continue;
    c:=THttpConn(fSlots[i].conn);
    if (c=nil) or (c.ws=nil) or not c.Connected then continue;
    c.ws.Close(WS_CLOSE_GOING_AWAY);
    c.WsFlush;
  end;
  FreeAndNil(fTCP); // frees all connections (their Destroy releases slots)
  inherited;
end;

procedure THttpServer.AcquireSlot(conn:TObject);
var i,n:integer;
begin
  n:=-1;
  for i:=0 to high(fSlots) do
    if not fSlots[i].active then begin n:=i; break; end;
  if n<0 then begin
    n:=length(fSlots);
    SetLength(fSlots,n+1);
  end;
  fSlots[n].conn:=conn;
  fSlots[n].active:=true;
  THttpConn(conn).slot:=n;
  inc(fActiveCount);
end;

procedure THttpServer.ReleaseSlot(slot:integer);
begin
  if (slot<0) or (slot>high(fSlots)) then exit;
  if not fSlots[slot].active then exit;
  fSlots[slot].active:=false;
  fSlots[slot].conn:=nil;
  dec(fActiveCount);
end;

function THttpServer.ConnFromHandle(handle:THttpReqHandle):TObject;
var slot:integer; gen:cardinal; c:THttpConn;
begin
  result:=nil;
  slot:=integer(cardinal(handle));
  gen:=cardinal(handle shr 32);
  if (slot<0) or (slot>high(fSlots)) then exit;
  if (not fSlots[slot].active) or (fSlots[slot].generation<>gen) then exit;
  c:=THttpConn(fSlots[slot].conn);
  if c.awaiting or (c.ws<>nil) then result:=c;
end;

function THttpServer.WsConn(handle:THttpReqHandle):TObject;
var c:THttpConn;
begin
  c:=THttpConn(ConnFromHandle(handle));
  if (c<>nil) and (c.ws=nil) then c:=nil;
  result:=c;
end;

procedure THttpServer.WsSend(handle:THttpReqHandle;data:pointer;size:integer);
var c:THttpConn;
begin
  c:=THttpConn(WsConn(handle));
  if c=nil then exit;
  c.ws.Send(data,size);
  c.WsFlush;
end;

procedure THttpServer.WsSend(handle:THttpReqHandle;const data:ByteArray);
begin
  WsSend(handle,pointer(data),length(data));
end;

procedure THttpServer.WsSend(handle:THttpReqHandle;const data:TWriteBuffer);
var
  buf:TBuffer;
begin
  if data.position=0 then WsSend(handle,nil,0)
  else begin
    buf:=data.AsBuffer;
    WsSend(handle,buf.data,buf.size);
  end;
end;

procedure THttpServer.WsSendText(handle:THttpReqHandle;const text:String8);
var c:THttpConn;
begin
  c:=THttpConn(WsConn(handle));
  if c=nil then exit;
  c.ws.SendText(text);
  c.WsFlush;
end;

procedure THttpServer.WsClose(handle:THttpReqHandle;code:word;const reason:String8);
var c:THttpConn;
begin
  c:=THttpConn(WsConn(handle));
  if c=nil then exit;
  c.ws.Close(code,reason);
  c.WsFlush;
end;

procedure THttpServer.WsSetDeadline(handle:THttpReqHandle;ms:integer);
var c:THttpConn;
begin
  c:=THttpConn(WsConn(handle));
  if c=nil then exit;
  if ms>0 then c.wsDeadline:=CoreTime.Ticks+ms
    else c.wsDeadline:=0;
end;

function THttpServer.RemoteIP(handle:THttpReqHandle):cardinal;
var c:THttpConn;
begin
  c:=THttpConn(ConnFromHandle(handle));
  if c<>nil then result:=c.clientIP else result:=0;
end;

function THttpServer.WebSocket(handle:THttpReqHandle):TWsSession;
var c:THttpConn;
begin
  c:=THttpConn(WsConn(handle));
  if c<>nil then result:=c.ws else result:=nil;
end;

function THttpServer.WsPendingBytes(handle:THttpReqHandle):integer;
var c:THttpConn;
begin
  c:=THttpConn(WsConn(handle));
  if c<>nil then result:=c.ws.outputBytes+c.SendQueueSize else result:=0;
end;

function THttpServer.IsAlive(handle:THttpReqHandle):boolean;
begin
  result:=ConnFromHandle(handle)<>nil;
end;

function THttpServer.ConnectionCount:integer;
begin
  result:=fActiveCount;
end;

procedure THttpServer.Respond(handle:THttpReqHandle;const body:String8;mime:String8;
      cacheControl:String8;compress:THttpCompress);
var c:THttpConn;
begin
  c:=THttpConn(ConnFromHandle(handle));
  if (c=nil) or (not c.awaiting) then exit;
  c.SendResponse(body,mime,cacheControl,compress);
end;

procedure THttpServer.RespondError(handle:THttpReqHandle;status:String8);
var c:THttpConn;
begin
  c:=THttpConn(ConnFromHandle(handle));
  if (c=nil) or (not c.awaiting) then exit;
  c.SendError(status);
end;

procedure THttpServer.Close(handle:THttpReqHandle);
var c:THttpConn;
begin
  c:=THttpConn(ConnFromHandle(handle));
  if c<>nil then c.Disconnect;
end;

procedure THttpServer.PenalizeIP(ip:cardinal;weight:integer);
var rec:TIPRec;
begin
  IPPenaltyRec(ip,rec); // decays in place
  rec.penalty:=rec.penalty+weight;
  rec.tick:=CoreTime.Ticks;
  if rec.penalty<=0 then fPenalties.Remove(ip)
  else fPenalties.Put(ip,rec);
end;

// decayed penalty for ip; rec is the (decayed) record, valid to re-Put
procedure THttpServer.IPPenaltyRec(ip:cardinal;out rec:TIPRec);
var nowT,elapsed,d:int64;
begin
  rec.penalty:=0; rec.tick:=CoreTime.Ticks;
  if not fPenalties.Get(ip,rec) then exit;
  nowT:=CoreTime.Ticks;
  elapsed:=nowT-rec.tick;
  if (elapsed>0) and (fPenaltyDecayPerSec>0) then begin
    d:=(elapsed*fPenaltyDecayPerSec) div 1000;
    rec.penalty:=rec.penalty-integer(d);
    if rec.penalty<0 then rec.penalty:=0;
    rec.tick:=nowT;
  end;
end;

function THttpServer.TrustsProxy(ip:cardinal):boolean;
begin
  result:=(fRealIPHeader<>'') and ((ip and $FF)=127);
end;

function THttpServer.IPPenalty(ip:cardinal):integer;
var rec:TIPRec;
begin
  IPPenaltyRec(ip,rec);
  result:=rec.penalty;
end;

procedure THttpServer.EnableGeoIP(dbPath:String8);
begin
  InitGeoIP(dbPath);
  fGeoIP:=true;
end;

procedure THttpServer.Poll;
var
  i:integer;
  c:THttpConn;
  nowT:int64;
  body:String8;
begin
  gActiveServer:=self;
  try
    fTCP.Poll; // accept + read (→dispatch) + flush + reap dead connections
  finally
    gActiveServer:=nil;
  end;
  // maintenance: expire deferred long-polls, reap idle keep-alive connections,
  // close connections that asked to close once their data is flushed.
  nowT:=CoreTime.Ticks;
  for i:=0 to high(fSlots) do begin
    if not fSlots[i].active then continue;
    c:=THttpConn(fSlots[i].conn);
    if c=nil then continue;
    if c.ws<>nil then begin // keepalive and timeouts of the session, not keepAliveTimeout
      if c.Connected then begin
        c.WsCheckDeadline(nowT);
        c.ws.Tick(nowT);
        c.WsPump;
      end;
      continue;
    end;
    if c.resumeInput and not c.deferred and c.Connected then begin
      c.resumeInput:=false;
      c.ProcessBufferedData;
      continue;
    end;
    if c.deferred and (nowT>=c.deferDeadline) then begin
      body:='';
      if Assigned(fOnDeferExpired) then body:=fOnDeferExpired(c.HandleValue);
      if c.deferred then c.SendResponse(body,'text/plain',''); // the callback may have replied
      continue;
    end;
    if c.wantClose and not c.awaiting then begin
      // the last response goes out first: wait for the send queue to drain, not forever
      if c.closeDeadline=0 then c.closeDeadline:=nowT+HTTP_CLOSE_LINGER;
      if (c.SendQueueSize=0) or (nowT>=c.closeDeadline) then c.Disconnect;
      continue;
    end;
    if (not c.deferred) and (not c.awaiting) and (fKeepAliveTimeout>0) and
          (nowT-c.lastActivity>fKeepAliveTimeout) then
      c.Disconnect; // idle keep-alive reaping
  end;
end;

end.
