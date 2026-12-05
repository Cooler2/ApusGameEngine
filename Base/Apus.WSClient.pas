// WebSocket client (ws://) over Apus.TCP: connects, performs the opening handshake and runs
// a TWsSession (Apus.WebSocket). Single-threaded and non-blocking: call Poll regularly.
// No TLS: wss:// is not supported.
// Copyright (C) 2026 Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.WSClient;
interface
uses Apus.Core, Apus.Types, Apus.WebSocket;

type
  TWsClient=class;
  TWsClientEvent=procedure(client:TWsClient) of object;
  TWsClientMessageEvent=procedure(client:TWsClient;const msg:TWsMessage) of object; // Text or Binary
  TWsClientCloseEvent=procedure(client:TWsClient;code:word;const reason:String8) of object;

  {$SCOPEDENUMS ON}
  // Idle - not connected yet; Connecting - TCP connect and the opening handshake;
  // Open - messages flow; Closing - our Close is sent, waiting for the answer; Closed - ended
  TWsClientState=(Idle,Connecting,Open,Closing,Closed);
  {$SCOPEDENUMS OFF}

  // One WebSocket connection to a server. Reusable: Connect again after Closed to reconnect.
  // Events are called from Poll, after its network I/O, in this order: onOpen, onMessage
  // for each received message, onClose. A handler may call Send, Close or Connect (e.g.
  // reconnect from onClose), but must not free the client.
  // With onMessage, received data is parsed one message at a time, each delivered before the
  // next is parsed: what a handler does (raise Session.maxMessageSize, Close, answer) applies
  // to the very next message, however TCP grouped them. After Close no message is delivered.
  // Not thread-safe: use from the thread that calls Poll.
  TWsClient=class
  private
    fState:TWsClientState;
    fUrl,fProtocol,fCloseReason:String8;
    fCloseCode:word;
    fHttpStatus:integer;
    fOnOpen:TWsClientEvent;
    fOnMessage:TWsClientMessageEvent;
    fOnClose:TWsClientCloseEvent;
    tcp:TObject;           // TWsTcp, nil when there is no connection
    fSession:TWsSession;
    key,protocols,request:String8;
    deadline:int64;        // Connecting: give up at this time
    lingerUntil:int64;     // Closed: wait for the server to drop TCP until this time
    openPending,closePending:boolean; // events to call at the end of Poll
    dropRequested:boolean; // free tcp at the end of the current Poll step
    dropping:boolean;      // tcp is being freed: ignore its callbacks
    gotData:boolean;       // the last tcp.Poll received something
    lostPending:boolean;   // TCP is gone: end the session once the received data is parsed
    inbox:ByteArray;       // received, not yet parsed: inbox[inboxPos..inboxLen-1]
    inboxPos,inboxLen:integer;
    generation:cardinal;   // bumped by Connect: stale event loops stop
    procedure Fail(const reason:String8);
    procedure SetClosed(code:word;const reason:String8);
    procedure SyncState;
    procedure Flush;
    procedure DropTcp;
    procedure DeliverEvents;
    procedure AddInput(data:pointer;size:integer);
    function FeedInbox:boolean;
    procedure CompactInbox;
    // TCP callbacks
    procedure TcpConnected;
    procedure TcpLost;
    procedure TcpData(var buf:TBuffer);
  public
    // --- settings, taken at the next Connect ---
    connectTimeout:integer; // ms for the TCP connect and the handshake together; default 10000
    maxMessageSize:integer; // limit for a received message, bytes; default 16 MB
    pingInterval:integer;   // keepalive: a Ping after this many ms of silence, 0 - off; default 30000

    constructor Create;
    destructor Destroy; override; // drops the connection, no events
    // Start connecting; the outcome comes from Poll: onOpen, or onClose with 1006 and the
    // reason (can't resolve, refused, unreachable, timeout, upgrade rejected - see httpStatus).
    // url: ws://host[:port][/path][?query], port 80 by default, path and query percent-encoded.
    // protocols: comma-separated subprotocols to offer or ''.
    // extraHeaders: complete header lines with CRLF each (Cookie, Authorization, Origin) or ''.
    // A host name is resolved here and blocks for the DNS lookup; an IP address doesn't.
    // Raises EError for a malformed URL or wss://. Allowed when Idle or Closed.
    procedure Connect(const url:String8;const protocols:String8='';const extraHeaders:String8='');
    // Network I/O, keepalive and timeouts, then events. Call regularly (e.g. every frame)
    procedure Poll;

    // --- while Open (ignored otherwise); data goes out at once ---
    procedure Send(data:pointer;size:integer); overload; // binary message
    procedure Send(const data:ByteArray); overload;      // binary message
    procedure Send(const data:TWriteBuffer); overload;   // binary message: what was written
    procedure SendText(const text:String8);              // text must be valid UTF-8
    // Close handshake: state=Closing until the server answers or closeTimeout passes, then onClose
    procedure Close(code:word=WS_CLOSE_NORMAL;const reason:String8='');

    // Without onMessage received messages wait here (bounded by the session's maxQueuedBytes)
    function Receive(out msg:TWsMessage):boolean;
    // Bytes produced but not yet accepted by the socket: throttle on it
    function PendingBytes:integer;
    // The protocol session for finer settings (pongTimeout, closeTimeout, limits) and state;
    // nil until the handshake is done. Valid until the next Connect
    function Session:TWsSession;

    property state:TWsClientState read fState;
    property url:String8 read fUrl;           // of the last Connect
    property protocol:String8 read fProtocol; // the subprotocol the server selected, '' if none
    // Valid when Closed: as TWsSession.closeCode/closeReason (the side that started the close
    // handshake), or 1006 with a description for a failed connect or a lost connection
    property closeCode:word read fCloseCode;
    property closeReason:String8 read fCloseReason;
    // HTTP status of the server's answer to the upgrade request: 101 when accepted, the
    // server's status when refused (e.g. 403), 0 if no answer came
    property httpStatus:integer read fHttpStatus;

    property onOpen:TWsClientEvent read fOnOpen write fOnOpen;
    property onMessage:TWsClientMessageEvent read fOnMessage write fOnMessage;
    // Once per Connect, whatever ended it: close handshake, failed connect or handshake,
    // timeout, lost connection
    property onClose:TWsClientCloseEvent read fOnClose write fOnClose;
  end;

implementation
uses SysUtils, Apus.Strings, Apus.Conv, Apus.Socket, Apus.TCP;

const
  MAX_READS_PER_POLL = 16; // up to 1 MB received per Poll (TTCPClient reads 64 KB at a time)

type
  // The TCP connection of a TWsClient: forwards its callbacks
  TWsTcp=class(TTCPClient)
    owner:TWsClient;
    procedure onConnect; override;
    procedure onDisconnect; override;
    procedure onDataReceived(var buf:TBuffer); override;
  end;

procedure TWsTcp.onConnect;
begin
  if not owner.dropping then owner.TcpConnected;
end;

procedure TWsTcp.onDisconnect;
begin
  if not owner.dropping then owner.TcpLost;
end;

procedure TWsTcp.onDataReceived(var buf:TBuffer);
begin
  if owner.dropping then buf.Skip(buf.BytesLeft)
    else owner.TcpData(buf);
end;

// ws://host[:port][/path][?query]; raises EError if malformed or not ws://
procedure ParseWsUrl(const url:String8;out host:String8;out port:word;out path:String8);
var
  rest,authority,portStr:String8;
  i,p,colon:integer;
begin
  for i:=1 to length(url) do
    if (url[i]<=' ') or (url[i]=#127) then raise EError.Create('WebSocket URL with a space or a control character: '+url);
  if url.StartsWith('wss://',true) then
    raise EError.Create('wss:// is not supported (no TLS): '+url);
  if not url.StartsWith('ws://',true) then
    raise EError.Create('Not a ws:// URL: '+url);
  if url.IndexOf('#')>0 then raise EError.Create('A fragment in a WebSocket URL: '+url);
  rest:=copy(url,6,length(url));
  p:=length(rest)+1;
  for i:=length(rest) downto 1 do
    if rest[i] in ['/','?'] then p:=i;
  authority:=copy(rest,1,p-1);
  path:=copy(rest,p,length(rest));
  if path='' then path:='/'
  else if path[1]='?' then path:='/'+path;
  if (authority.IndexOf('@')>0) or (authority.IndexOf('[')>0) then
    raise EError.Create('User info or an IPv6 address in a WebSocket URL: '+url);
  port:=80;
  colon:=authority.IndexOf(':');
  host:=authority;
  if colon>0 then begin
    host:=authority.Left(colon-1);
    portStr:=authority.Substr(colon+1);
    if (portStr='') or (length(portStr)>5) then raise EError.Create('Bad port in '+url);
    for i:=1 to length(portStr) do
      if not (portStr[i] in ['0'..'9']) then raise EError.Create('Bad port in '+url);
    i:=Conv.ToInt(portStr);
    if (i<1) or (i>65535) then raise EError.Create('Bad port in '+url);
    port:=i;
  end;
  if host='' then raise EError.Create('No host in '+url);
end;

// Status code from the start of an HTTP response ('HTTP/1.1 403 Forbidden' -> 403), 0 if none
function ResponseStatus(p:PByte;size:integer):integer;
var
  i,start:integer;
begin
  result:=0;
  start:=0;
  for i:=0 to Min(size,64)-1 do
    if p[i]=32 then begin start:=i+1; break; end;
  if start=0 then exit;
  for i:=start to Min(size,start+3)-1 do begin
    if not (p[i] in [48..57]) then exit(0);
    result:=result*10+p[i]-48;
  end;
end;

{ TWsClient }

constructor TWsClient.Create;
begin
  connectTimeout:=10000;
  maxMessageSize:=16 shl 20;
  pingInterval:=30000;
  fState:=TWsClientState.Idle;
end;

destructor TWsClient.Destroy;
begin
  DropTcp;
  FreeAndNil(fSession);
  inherited;
end;

procedure TWsClient.Connect(const url,protocols,extraHeaders:String8);
var
  host,path,hostHeader:String8;
  port:word;
  ip:cardinal;
  t:TWsTcp;
begin
  ASSERT(fState in [TWsClientState.Idle,TWsClientState.Closed],'WsClient: Connect while connected');
  if not (fState in [TWsClientState.Idle,TWsClientState.Closed]) then exit;
  ParseWsUrl(url,host,port,path);
  // forget the previous connection
  DropTcp;
  FreeAndNil(fSession);
  inc(generation);
  openPending:=false;
  closePending:=false;
  lostPending:=false;
  inboxPos:=0;
  inboxLen:=0;
  fUrl:=url;
  fProtocol:='';
  fCloseCode:=0;
  fCloseReason:='';
  fHttpStatus:=0;
  self.protocols:=protocols;
  fState:=TWsClientState.Connecting;
  deadline:=CoreTime.Ticks+connectTimeout;
  hostHeader:=host;
  if port<>80 then hostHeader:=hostHeader+':'+Conv.ToStr(port);
  key:=WsNewClientKey;
  request:=WsClientRequest(hostHeader,path,key,protocols,extraHeaders);
  ip:=ResolveIPv4Address(host);
  if ip=0 then begin
    Fail('Cannot resolve '+host);
    exit;
  end;
  t:=TWsTcp.Create;
  t.owner:=self;
  tcp:=t;
  try
    t.Connect(string(Conv.FormatIp(ip)+':'+Conv.ToStr(port)),-1); // may call onConnect at once
  except
    on e:Exception do Fail('Connect to '+host+' failed: '+String8(e.Message));
  end;
end;

procedure TWsClient.Poll;
var
  i:integer;
  t:TWsTcp;
begin
  for i:=1 to MAX_READS_PER_POLL do begin
    t:=TWsTcp(tcp);
    if (t=nil) or dropRequested then break;
    gotData:=false;
    try
      t.Poll;
    except
      on e:Exception do TcpLost;
    end;
    // a failed TCP connect doesn't call onDisconnect: it just stops connecting
    if (fState=TWsClientState.Connecting) and not t.connected and not t.connecting and
      not dropRequested then Fail('Connection to '+fUrl+' failed');
    if not gotData then break;
  end;
  if dropRequested then DropTcp;
  case fState of
    TWsClientState.Connecting:
      if CoreTime.Ticks>=deadline then begin
        if tcp<>nil then
          if TWsTcp(tcp).connected then Fail('No answer to the upgrade request')
            else Fail('Connect timeout');
        DropTcp;
      end;
    TWsClientState.Open,TWsClientState.Closing: begin
      fSession.Tick(CoreTime.Ticks);
      Flush;
      SyncState;
    end;
    TWsClientState.Closed:
      // RFC 6455 7.1.1: the server drops TCP first; don't wait for it forever
      if (tcp<>nil) and (CoreTime.Ticks>=lingerUntil) then DropTcp;
  end;
  DeliverEvents;
end;

procedure TWsClient.Send(data:pointer;size:integer);
begin
  if fState<>TWsClientState.Open then exit;
  fSession.Send(data,size);
  Flush;
end;

procedure TWsClient.Send(const data:ByteArray);
begin
  Send(pointer(data),length(data));
end;

procedure TWsClient.Send(const data:TWriteBuffer);
var
  buf:TBuffer;
begin
  if data.position=0 then Send(nil,0)
  else begin
    buf:=data.AsBuffer;
    Send(buf.data,buf.size);
  end;
end;

procedure TWsClient.SendText(const text:String8);
begin
  if fState<>TWsClientState.Open then exit;
  fSession.SendText(text);
  Flush;
end;

procedure TWsClient.Close(code:word;const reason:String8);
begin
  if fState<>TWsClientState.Open then exit;
  fSession.Close(code,reason);
  Flush;
  SyncState;
end;

function TWsClient.Receive(out msg:TWsMessage):boolean;
begin
  result:=(fSession<>nil) and fSession.Receive(msg);
end;

function TWsClient.PendingBytes:integer;
begin
  result:=0;
  if fSession<>nil then inc(result,fSession.outputBytes);
  if tcp<>nil then inc(result,TWsTcp(tcp).SendQueueSize);
end;

function TWsClient.Session:TWsSession;
begin
  result:=fSession;
end;

procedure TWsClient.SetClosed(code:word;const reason:String8);
begin
  fState:=TWsClientState.Closed;
  fCloseCode:=code;
  fCloseReason:=reason;
  closePending:=true;
end;

procedure TWsClient.Fail(const reason:String8);
begin
  if fState in [TWsClientState.Idle,TWsClientState.Closed] then exit;
  if fSession<>nil then fSession.ConnectionLost(reason);
  SetClosed(WS_CLOSE_ABNORMAL,reason);
  dropRequested:=true;
end;

// Follow the session: Closing after our Close, Closed when it ends
procedure TWsClient.SyncState;
begin
  if fSession=nil then exit;
  case fSession.state of
    TWsState.Closing:
      if fState=TWsClientState.Open then fState:=TWsClientState.Closing;
    TWsState.Closed:
      if fState in [TWsClientState.Open,TWsClientState.Closing] then begin
        SetClosed(fSession.closeCode,fSession.closeReason);
        if fSession.closeCode=WS_CLOSE_ABNORMAL then dropRequested:=true // timeout: nothing to wait for
          else lingerUntil:=CoreTime.Ticks+fSession.closeTimeout;
      end;
  end;
end;

procedure TWsClient.Flush;
var
  data:ByteArray;
  buf:TBuffer;
begin
  if (fSession=nil) or (tcp=nil) or not TWsTcp(tcp).connected then exit;
  if not fSession.TakeOutput(data) then exit;
  buf.Create(@data[0],length(data));
  TWsTcp(tcp).SendData(buf);
end;

procedure TWsClient.DropTcp;
begin
  dropRequested:=false;
  if tcp=nil then exit;
  dropping:=true;
  try
    FreeAndNil(tcp); // TTCPClient.Destroy disconnects
  finally
    dropping:=false;
  end;
end;

procedure TWsClient.AddInput(data:pointer;size:integer);
begin
  if size<=0 then exit;
  if inboxLen+size>length(inbox) then SetLength(inbox,Max(inboxLen+size,length(inbox)*2));
  move(data^,inbox[inboxLen],size);
  inc(inboxLen,size);
end;

// Parse received data: one message with onMessage (so the handler sees it before the next
// is parsed), else all complete ones. true if something was consumed
function TWsClient.FeedInbox:boolean;
var
  buf:TBuffer;
  left:integer;
begin
  result:=false;
  if (fSession=nil) or (inboxPos>=inboxLen) then exit;
  if fSession.state=TWsState.Closed then begin
    inboxPos:=inboxLen; // nothing to read after the close
    exit;
  end;
  left:=inboxLen-inboxPos;
  buf.Create(@inbox[inboxPos],left);
  fSession.Feed(buf,Assigned(fOnMessage)); // a partial frame stays
  inc(inboxPos,left-buf.BytesLeft);
  Flush; // pongs, the close echo
  SyncState;
  result:=buf.BytesLeft<left;
end;

procedure TWsClient.CompactInbox;
begin
  if inboxPos=0 then exit;
  dec(inboxLen,inboxPos);
  if inboxLen>0 then move(inbox[inboxPos],inbox[0],inboxLen)
    else if length(inbox)>1 shl 20 then inbox:=nil; // don't keep a big buffer for nothing
  inboxPos:=0;
end;

procedure TWsClient.DeliverEvents;
var
  gen:cardinal;
  msg:TWsMessage;
begin
  gen:=generation;
  if openPending then begin
    openPending:=false;
    if Assigned(fOnOpen) then fOnOpen(self);
    if gen<>generation then exit; // the handler reconnected
  end;
  repeat
    if Assigned(fOnMessage) then
      while (gen=generation) and (fSession<>nil) and (fState<>TWsClientState.Closing) and
        fSession.Receive(msg) do fOnMessage(self,msg);
    if gen<>generation then exit;
  until not FeedInbox;
  CompactInbox;
  if lostPending then begin
    lostPending:=false;
    if fState in [TWsClientState.Open,TWsClientState.Closing] then begin
      fSession.ConnectionLost('Connection lost');
      SyncState;
    end;
    inboxLen:=0; // a partial frame: never completes
  end;
  if closePending then begin
    closePending:=false;
    if Assigned(fOnClose) then fOnClose(self,fCloseCode,fCloseReason);
  end;
end;

procedure TWsClient.TcpConnected;
var
  buf:TBuffer;
begin
  if fState<>TWsClientState.Connecting then exit;
  TWsTcp(tcp).SetNoDelay; // small messages go out at once, not after Nagle's delay
  buf.CreateFrom(request);
  TWsTcp(tcp).SendData(buf);
end;

procedure TWsClient.TcpLost;
begin
  case fState of
    TWsClientState.Connecting:
      Fail('Connection closed during the handshake');
    TWsClientState.Open,TWsClientState.Closing: begin
      lostPending:=true; // what came before is parsed and delivered first
      dropRequested:=true;
    end;
    TWsClientState.Closed:
      dropRequested:=true; // the server dropped TCP after the close handshake, as it should
  end;
end;

procedure TWsClient.TcpData(var buf:TBuffer);
var
  error:String8;
begin
  gotData:=true;
  if fState=TWsClientState.Connecting then
    case WsCheckResponse(buf,key,protocols,fProtocol,error) of
      TWsHandshakeResult.NeedMore:exit;
      TWsHandshakeResult.Rejected:begin
        fHttpStatus:=ResponseStatus(buf.readPos,buf.BytesLeft);
        buf.Skip(buf.BytesLeft);
        Fail(error);
        exit;
      end;
      TWsHandshakeResult.Accepted:begin
        fHttpStatus:=101;
        fSession:=TWsSession.Create(TWsRole.Client,maxMessageSize);
        fSession.pingInterval:=pingInterval;
        fState:=TWsClientState.Open;
        openPending:=true;
      end;
    end;
  // parsed in DeliverEvents, interleaved with onMessage
  if (fSession<>nil) and (fState<>TWsClientState.Closed) and not lostPending then
    AddInput(buf.readPos,buf.BytesLeft);
  buf.Skip(buf.BytesLeft);
end;

end.
