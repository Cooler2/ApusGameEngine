// WebSocket protocol (RFC 6455) without sockets: opening handshake, frame encoding,
// incremental frame parsing and the connection state (TWsSession). Transport-agnostic:
// feed received bytes in, send the produced bytes over any byte stream (Apus.TCP, TLS, ...).
// Copyright (C) 2026 Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.WebSocket;
interface
uses Apus.Core, Apus.Types;

const
  // Close status codes (RFC 6455 7.4.1)
  WS_CLOSE_NORMAL         = 1000;
  WS_CLOSE_GOING_AWAY     = 1001;
  WS_CLOSE_PROTOCOL_ERROR = 1002;
  WS_CLOSE_UNSUPPORTED    = 1003; // data type the endpoint can't accept
  WS_CLOSE_NO_STATUS      = 1005; // reserved: close frame without a code, never sent
  WS_CLOSE_ABNORMAL       = 1006; // reserved: dropped without a close frame, never sent
  WS_CLOSE_INVALID_DATA   = 1007; // e.g. a text message is not valid UTF-8
  WS_CLOSE_POLICY         = 1008;
  WS_CLOSE_TOO_BIG        = 1009;
  WS_CLOSE_INTERNAL_ERROR = 1011;

  WS_MAX_CONTROL_PAYLOAD = 125;
  WS_MAX_FRAME_HEADER    = 14;  // 2 + 8 (64-bit length) + 4 (masking key)
  // Bookkeeping cost of one queued message (record, array header, allocator granularity),
  // counted in TWsSession.queuedBytes so that a flood of tiny messages is bounded too
  WS_MESSAGE_OVERHEAD    = 64;

type
  {$SCOPEDENUMS ON}
  TWsOpcode=(Continuation=0,Text=1,Binary=2,Close=8,Ping=9,Pong=10);
  // Client masks outgoing frames and rejects masked incoming ones; server - the opposite
  TWsRole=(Server,Client);
  TWsParseResult=(NeedMore,Message,Error);
  TWsHandshakeResult=(NeedMore,Accepted,Rejected);
  {$SCOPEDENUMS OFF}

  // One complete data message or one control frame
  TWsMessage=record
    opcode:TWsOpcode;  // Text, Binary, Close, Ping or Pong (never Continuation)
    data:ByteArray;    // unmasked payload; for Close - the reason (without the code)
    closeCode:word;    // Close only: status code, WS_CLOSE_NO_STATUS if the frame has none
    function Text:String8; // data as a string (Text message, Close reason); copies
    // data for reading (ReadInt, ReadString...), no copy: valid while data lives
    function AsBuffer:TBuffer;
  end;

  // Incremental frame parser for one connection: unmasks, reassembles fragmented messages
  // and validates the stream (RSV bits, opcodes, masking, control frame rules, UTF-8 of
  // text messages and close reasons, close codes, size limits).
  // No extensions are negotiated, so any RSV bit is a protocol error.
  TWsParser=record
    role:TWsRole;
    maxMessageSize:integer; // limit for an assembled data message, bytes
    errorCode:word;         // after Error: close code to send (1002, 1007 or 1009)
    errorText:String8;      // after Error: description for the log
    procedure Init(role:TWsRole;maxMessageSize:integer=1 shl 20);
    // Parse the next message from buf, starting at its current position. Complete frames are
    // consumed (the position advances), a partial frame stays unread for the next call.
    // Call repeatedly until NeedMore or Error. Control frames are returned as soon as they
    // arrive, also between fragments of a data message. A frame whose declared length exceeds
    // the limit fails at once, without waiting for its payload. After Error the parser stays
    // failed: the connection must be closed.
    function Next(var buf:TBuffer;out msg:TWsMessage):TWsParseResult;
  private
    type
      TFrameHeader=record
        fin,masked:boolean;
        op:byte;
        size:integer;    // payload size
        hdrSize:integer; // header size including the masking key
        key:array[0..3] of byte;
      end;
    var
    fragActive:boolean;   // a fragmented data message is being assembled
    fragOpcode:TWsOpcode; // its opcode (Text or Binary)
    fragData:ByteArray;   // its payload so far (capacity may exceed fragSize)
    fragSize:integer;
    failed:boolean;
    function Fail(code:word;const text:String8):TWsParseResult;
    // Read and check the header of the frame at buf's position, nothing is consumed.
    // Message - the whole frame is in buf; NeedMore - it isn't yet; Error - protocol error
    function PeekFrame(const buf:TBuffer;out hdr:TFrameHeader):TWsParseResult;
    // A complete control frame (Close, Ping, Pong) as a message
    function ControlMessage(const hdr:TFrameHeader;payload:PByte;out msg:TWsMessage):TWsParseResult;
    // Append a data frame to the fragmented message; Message when it is complete
    function AddFragment(const hdr:TFrameHeader;payload:PByte;out msg:TWsMessage):TWsParseResult;
  end;

  {$SCOPEDENUMS ON}
  TWsState=(Open,Closing,Closed);
  {$SCOPEDENUMS OFF}

  // Protocol state of one WebSocket connection after the handshake, without I/O: the transport
  // feeds received bytes in and writes out the bytes the session produced. Control frames are
  // handled here: Ping is answered with Pong, the close handshake is completed, a protocol
  // error closes the connection with the proper code. Optional keepalive pings a silent peer.
  // When state becomes Closed the transport flushes the output and closes the connection
  // (a server - at once; a client, per RFC 6455 7.1.1, preferably after a short wait for the
  // server to drop it).
  //
  // Memory per connection is bounded against a hostile peer:
  // - the transport keeps only the unconsumed tail of the stream: one partial frame, at most
  //   maxMessageSize+WS_MAX_FRAME_HEADER bytes (a longer frame fails on its header);
  // - a fragmented message being assembled: at most maxMessageSize;
  // - messages waiting for Receive: at most maxQueuedBytes (payload + WS_MESSAGE_OVERHEAD
  //   each), beyond that the session closes with 1008 (Feed with oneMessage lets a transport
  //   that delivers at once keep the queue at one message);
  // - after the close handshake input is consumed and dropped;
  // - Pings arriving in one Feed are answered with one Pong (to the last of them), so the
  //   output a peer can provoke is smaller than its own input.
  // The transport must still bound its send queue: a peer that doesn't read is the transport's
  // business (outputBytes shows what the session has not handed over yet).
  //
  // Unauthenticated peers: keep the limits low (e.g. maxMessageSize of a few KB) until the
  // peer proves who it is, then raise them; both limits can be changed at any time.
  // Not thread-safe: use from the thread that polls the transport.
  TWsSession=class
  private
    fState:TWsState;
    fCloseCode:word;
    fCloseReason:String8;
    fPingInterval,fPongTimeout,fCloseTimeout:integer;
    parser:TWsParser;
    masked:boolean;          // role=Client
    inbox:array of TWsMessage;
    inboxHead,inboxCount:integer;
    fQueuedBytes,fMaxQueuedBytes:int64;
    output:ByteArray;
    outputSize:integer;
    pongPending:boolean;     // a Ping arrived in the current Feed: answer with pongData
    pongData:ByteArray;
    dataSeen:boolean;        // something arrived since the last Tick
    lastReceived,pingSent,closeSent:int64; // CoreTime.Ticks, 0 - not yet
    procedure Enqueue(const msg:TWsMessage);
    procedure AddFrame(opcode:TWsOpcode;data:pointer;size:integer);
    procedure AddClose(code:word;const reason:String8);
    procedure FlushPong;
    // Send Close with the code (unless already sent) and become Closed
    procedure CloseWithError(code:word;const reason:String8);
    procedure SetClosed(code:word;const reason:String8);
    function GetMaxMessageSize:integer;
    procedure SetMaxMessageSize(value:integer);
  public
    constructor Create(role:TWsRole;maxMessageSize:integer=1 shl 20);
    // --- input ---
    // Process received bytes: complete frames are consumed, a partial frame stays in buf.
    // oneMessage: return as soon as a data message is queued, so the transport can hand it to
    // the application before the next one is parsed (a limit raised by the handler, e.g. after
    // a login, applies to the very next message; Receive keeps the queue short). Call again
    // while it consumes bytes.
    // Data messages arriving after our own Close (state=Closing) are dropped, as browsers do;
    // once Closed, all input is consumed and ignored.
    // Any call with unread bytes counts as activity for keepalive (a long frame in progress
    // keeps the session alive), so call it only when new data has arrived.
    procedure Feed(var buf:TBuffer;oneMessage:boolean=false);
    // Next received data message (Text or Binary); false if none is queued
    function Receive(out msg:TWsMessage):boolean;
    // The transport lost or dropped the connection without a close handshake:
    // state=Closed, code 1006 with the reason
    procedure ConnectionLost(const reason:String8='Connection lost');
    // --- output (ignored unless state=Open) ---
    procedure Send(data:pointer;size:integer); overload; // binary message
    procedure Send(const data:ByteArray); overload;      // binary message
    procedure SendText(const text:String8);              // text must be valid UTF-8
    procedure Ping;
    // Start the close handshake: state=Closing until the peer answers or closeTimeout passes.
    // code: a valid close code (1000-1003, 1007-1014, 3000-4999) or WS_CLOSE_NO_STATUS for
    // a Close without a code; anything else is a programmer error, replaced by 1011
    procedure Close(code:word=WS_CLOSE_NORMAL;const reason:String8='');
    // Bytes to write to the transport; false if nothing is pending
    function TakeOutput(out data:ByteArray):boolean;
    // --- time ---
    // Call regularly with CoreTime.Ticks: keepalive pings and close/pong timeouts
    procedure Tick(nowMS:int64);
    property state:TWsState read fState;
    // Valid when Closed: why the side that ended the connection did it. The code and reason of
    // the peer's Close if the peer started the close handshake; ours if we did (the Close
    // arguments; the peer's answer only confirms them), or a parser error code, or
    // WS_CLOSE_ABNORMAL for a timeout or a lost connection
    property closeCode:word read fCloseCode;
    property closeReason:String8 read fCloseReason;
    // Messages waiting for Receive: payload + WS_MESSAGE_OVERHEAD each
    property queuedBytes:int64 read fQueuedBytes;
    // Limit for queuedBytes: a message that doesn't fit closes the session with 1008.
    // Default: room for 4 messages of maxMessageSize, 4*(maxMessageSize+WS_MESSAGE_OVERHEAD)
    property maxQueuedBytes:int64 read fMaxQueuedBytes write fMaxQueuedBytes;
    // Limit for one data message; a bigger one closes the session with 1009.
    // Setting it resets maxQueuedBytes to its default: set maxQueuedBytes after it
    property maxMessageSize:integer read GetMaxMessageSize write SetMaxMessageSize;
    property outputBytes:integer read outputSize; // produced, not yet taken by TakeOutput
    // Keepalive: after pingInterval ms of silence Tick sends a Ping, then waits pongTimeout ms
    // for any incoming data (not necessarily the Pong) before closing with 1006.
    // A manual Ping doesn't start this timer.
    property pingInterval:integer read fPingInterval write fPingInterval; // 0 - off
    property pongTimeout:integer read fPongTimeout write fPongTimeout;
    property closeTimeout:integer read fCloseTimeout write fCloseTimeout; // ms to wait for the peer's Close
  end;

// --- Frames ---

// Encode a single frame: header + payload, ready to send. masked=true for the client role
// (a random masking key is generated). fin=false with opcode Text/Binary starts a fragmented
// message, continue it with Continuation.
function WsEncodeFrame(opcode:TWsOpcode;data:pointer;size:integer;masked:boolean;fin:boolean=true):ByteArray; overload;
function WsEncodeFrame(opcode:TWsOpcode;const data:ByteArray;masked:boolean;fin:boolean=true):ByteArray; overload;
function WsEncodeFrame(opcode:TWsOpcode;const text:String8;masked:boolean;fin:boolean=true):ByteArray; overload;
// Close frame with a status code and a reason (cut on a UTF-8 boundary to fit 125 bytes).
// code=WS_CLOSE_NO_STATUS gives an empty close frame; a reserved or invalid code is
// a programmer error (ASSERT), replaced by WS_CLOSE_INTERNAL_ERROR.
function WsEncodeClose(code:word;const reason:String8;masked:boolean):ByteArray;

// --- Opening handshake ---

// Sec-WebSocket-Accept value for a client key: base64(SHA-1(key+GUID))
function WsAcceptKey(const clientKey:String8):String8;
// Client: random 16-byte key, base64
function WsNewClientKey:String8;
// Client: opening HTTP request. path - with leading '/' and query, already percent-encoded;
// protocols - comma-separated subprotocols or ''; extraHeaders - complete lines with CRLF each
// (e.g. Origin, Cookie) or ''. host, path and protocols must not contain CR/LF.
function WsClientRequest(const host,path,key:String8;const protocols:String8='';
  const extraHeaders:String8=''):String8;
// Server: check the upgrade request headers (values as received; token lists such as
// "keep-alive, Upgrade" are accepted). On failure returns false and the HTTP status to answer
// with in error: '405 Method Not Allowed', '400 Bad Request', or '426 Upgrade Required' for
// a wrong version (the response must then carry "Sec-WebSocket-Version: 13").
// This is only the protocol check: whether this peer may upgrade at all (a session cookie,
// a token in the query - browsers can't add headers to the upgrade request) is decided by
// the server before it answers with WsServerResponse.
function WsCheckRequest(const method,upgrade,connection,version,key:String8;out error:String8):boolean;
// Server: 101 Switching Protocols response; protocol - the selected subprotocol or ''
function WsServerResponse(const clientKey:String8;const protocol:String8=''):String8;
// Client: check the server response at the current position of buf. protocols - the list
// offered in WsClientRequest ('' if none): a subprotocol outside it (exact match) is rejected.
// Accepted - the header is consumed (frames may follow in the same buffer) and protocol gets
// the selected subprotocol or ''; NeedMore - the header is incomplete, nothing consumed;
// Rejected - error tells why
function WsCheckResponse(var buf:TBuffer;const clientKey,protocols:String8;
  out protocol,error:String8):TWsHandshakeResult;

implementation
uses Apus.Strings, Apus.Conv, Apus.Crypto;

const
  WS_GUID = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
  CRLF = #13#10;
  MAX_RESPONSE_HEADER = 16384; // client: a longer handshake response is rejected

type
  TCloseBuf=array[0..WS_MAX_CONTROL_PAYLOAD-1] of byte;

threadvar
  rng:TRandom;
  rngReady:boolean;

// Masking keys and client keys. RFC 6455 5.3 asks for a strong entropy source: masking protects
// proxies from script-crafted payloads. Only our own native client masks (browsers mask by
// themselves), so PCG32 mixed with the microsecond clock is a deliberate simplification;
// an OS CSPRNG may replace it later.
function RandomDWord:cardinal;
begin
  if not rngReady then begin
    rng.InitUnique;
    rngReady:=true;
  end;
  result:=rng.Next xor cardinal(CoreTime.TicksUs);
end;

// Does a comma-separated header value contain the token (case-insensitive)?
function HasToken(const list,token:String8):boolean;
var
  parts:Strings8;
  i:integer;
begin
  parts:=list.Split(',');
  for i:=0 to high(parts) do
    if parts[i].Trim.Same(token) then exit(true);
  result:=false;
end;

// Same, but case-sensitive: subprotocol names
function HasExactToken(const list,token:String8):boolean;
var
  parts:Strings8;
  i:integer;
begin
  parts:=list.Split(',');
  for i:=0 to high(parts) do
    if parts[i].Trim=token then exit(true);
  result:=false;
end;

// Client key: base64 of 16 bytes = 22 base64 chars + '=='
function IsValidClientKey(const key:String8):boolean;
var
  i:integer;
begin
  result:=false;
  if (length(key)<>24) or (key[23]<>'=') or (key[24]<>'=') then exit;
  for i:=1 to 22 do
    if not (key[i] in ['A'..'Z','a'..'z','0'..'9','+','/']) then exit;
  result:=true;
end;

// Codes an endpoint may send in a Close frame (1004-1006 and 1015 are reserved)
function IsValidCloseCode(code:word):boolean;
begin
  result:=((code>=1000) and (code<=1003)) or ((code>=1007) and (code<=1014)) or
          ((code>=3000) and (code<=4999));
end;

// Close code to put on the wire: a reserved or invalid one is a programmer error
function CheckedCloseCode(code:word):word;
begin
  result:=code;
  if (code<>WS_CLOSE_NO_STATUS) and not IsValidCloseCode(code) then begin
    ASSERT(false,'Reserved or invalid close code '+Conv.ToStr(code));
    result:=WS_CLOSE_INTERNAL_ERROR;
  end;
end;

// XOR with the 4-byte key repeated; byte i of the payload uses key[i and 3]
procedure Unmask(p:PByte;size:integer;const key:array of byte);
var
  i,k:integer;
  key64:uint64;
  kb:array[0..7] of byte absolute key64;
  q:PUInt64;
begin
  i:=0;
  // bytes up to an 8-byte boundary, so the words below are aligned on any CPU
  while (i<size) and ((UIntPtr(p+i) and 7)<>0) do begin
    p[i]:=p[i] xor key[i and 3];
    inc(i);
  end;
  if size-i>=8 then begin
    // the key as it repeats from position i, laid out in memory order: endian-neutral
    for k:=0 to 7 do kb[k]:=key[(i+k) and 3];
    q:=PUInt64(p+i);
    while size-i>=8 do begin
      q^:=q^ xor key64;
      inc(q);
      inc(i,8);
    end;
  end;
  while i<size do begin
    p[i]:=p[i] xor key[i and 3];
    inc(i);
  end;
end;

// Write a frame at dst[pos], growing dst (doubling) if needed; pos advances past the frame
procedure EncodeFrameTo(var dst:ByteArray;var pos:integer;opcode:TWsOpcode;data:pointer;size:integer;
  masked,fin:boolean);
var
  hdrSize,i:integer;
  b0:byte;
  mask:cardinal;
  key:array[0..3] of byte;
  h,p:PByte;
begin
  ASSERT(size>=0);
  ASSERT((ord(opcode)<8) or (fin and (size<=WS_MAX_CONTROL_PAYLOAD)),'Invalid control frame');
  hdrSize:=2;
  if size>65535 then inc(hdrSize,8)
  else if size>=126 then inc(hdrSize,2);
  if masked then inc(hdrSize,4);
  if pos+hdrSize+size>length(dst) then
    SetLength(dst,Max(pos+hdrSize+size,length(dst)*2));
  h:=PByte(dst)+pos;
  b0:=ord(opcode);
  if fin then b0:=b0 or $80;
  h[0]:=b0;
  if size>65535 then begin
    h[1]:=127;
    for i:=0 to 7 do h[9-i]:=byte(uint64(size) shr (i*8));
  end else
  if size>=126 then begin
    h[1]:=126;
    h[2]:=byte(size shr 8);
    h[3]:=byte(size);
  end else
    h[1]:=size;
  p:=h+hdrSize; // not @dst[...]: past the end for an empty payload
  if size>0 then move(data^,p^,size);
  if masked then begin
    h[1]:=h[1] or $80;
    mask:=RandomDWord;
    move(mask,key,4);
    move(key,h[hdrSize-4],4);
    if size>0 then Unmask(p,size,key);
  end;
  inc(pos,hdrSize+size);
end;

// Close frame payload: code + reason cut on a UTF-8 boundary; returns its size
function ClosePayload(code:word;const reason:String8;out payload:TCloseBuf):integer;
begin
  code:=CheckedCloseCode(code);
  if code=WS_CLOSE_NO_STATUS then exit(0);
  payload[0]:=code shr 8;
  payload[1]:=code and $FF;
  result:=length(reason);
  if result>WS_MAX_CONTROL_PAYLOAD-2 then begin
    result:=WS_MAX_CONTROL_PAYLOAD-2;
    // don't cut a multibyte character: back off while the next byte is a continuation byte
    while (result>0) and ((byte(reason[result+1]) and $C0)=$80) do dec(result);
  end;
  if result>0 then move(reason[1],payload[2],result);
  inc(result,2);
end;

// Unmasked copy of a payload
function CopyPayload(src:PByte;size:integer;masked:boolean;const key:array of byte):ByteArray;
begin
  result:=nil;
  SetLength(result,size);
  if size=0 then exit;
  move(src^,result[0],size);
  if masked then Unmask(@result[0],size,key);
end;

{ TWsMessage }

function TWsMessage.Text:String8;
begin
  SetLength(result,length(data));
  if length(data)>0 then move(data[0],result[1],length(data));
end;

function TWsMessage.AsBuffer:TBuffer;
begin
  result.CreateFrom(data);
end;

{ TWsParser }

procedure TWsParser.Init(role:TWsRole;maxMessageSize:integer);
begin
  self.role:=role;
  self.maxMessageSize:=maxMessageSize;
  errorCode:=0;
  errorText:='';
  fragActive:=false;
  fragData:=nil;
  fragSize:=0;
  failed:=false;
end;

function TWsParser.Fail(code:word;const text:String8):TWsParseResult;
begin
  failed:=true;
  errorCode:=code;
  errorText:=text;
  fragData:=nil;
  result:=TWsParseResult.Error;
end;

function TWsParser.PeekFrame(const buf:TBuffer;out hdr:TFrameHeader):TWsParseResult;
var
  p:PByte;
  avail,i:integer;
  len:uint64;
begin
  avail:=buf.BytesLeft;
  if avail<2 then exit(TWsParseResult.NeedMore);
  p:=buf.readPos;
  hdr.fin:=(p[0] and $80)<>0;
  hdr.op:=p[0] and $0F;
  hdr.masked:=(p[1] and $80)<>0;
  // checks that don't need the rest of the header
  if (p[0] and $70)<>0 then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'RSV bits set without an extension'));
  if not (hdr.op in [0,1,2,8,9,10]) then
    exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Unknown opcode '+Conv.ToStr(hdr.op)));
  if hdr.masked<>(role=TWsRole.Server) then begin
    if hdr.masked then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Masked frame from the server'))
      else exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Unmasked frame from the client'));
  end;
  if hdr.op>=8 then begin
    if not hdr.fin then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Fragmented control frame'));
    if (p[1] and $7F)>WS_MAX_CONTROL_PAYLOAD then
      exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Control frame payload over 125 bytes'));
  end else
  if hdr.op=0 then begin
    if not fragActive then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Continuation without a message'));
  end else
    if fragActive then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'New message inside a fragmented one'));
  // payload length: the shortest form is required
  len:=p[1] and $7F;
  hdr.hdrSize:=2;
  if len=126 then begin
    if avail<4 then exit(TWsParseResult.NeedMore);
    len:=(cardinal(p[2]) shl 8) or p[3];
    if len<126 then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Non-minimal 16-bit payload length'));
    hdr.hdrSize:=4;
  end else
  if len=127 then begin
    if avail<10 then exit(TWsParseResult.NeedMore);
    len:=0;
    for i:=2 to 9 do len:=(len shl 8) or p[i];
    if (len shr 63)<>0 then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Invalid payload length'));
    if len<=65535 then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Non-minimal 64-bit payload length'));
    hdr.hdrSize:=10;
  end;
  if (hdr.op<8) and (uint64(fragSize)+len>uint64(maxMessageSize)) then
    exit(Fail(WS_CLOSE_TOO_BIG,'Message exceeds '+Conv.ToStr(maxMessageSize)+' bytes'));
  if hdr.masked then begin
    if avail<hdr.hdrSize+4 then exit(TWsParseResult.NeedMore);
    move(p[hdr.hdrSize],hdr.key,4);
    inc(hdr.hdrSize,4);
  end;
  hdr.size:=integer(len); // fits: limited by maxMessageSize or 125
  if avail-hdr.hdrSize<hdr.size then exit(TWsParseResult.NeedMore);
  result:=TWsParseResult.Message;
end;

function TWsParser.ControlMessage(const hdr:TFrameHeader;payload:PByte;out msg:TWsMessage):TWsParseResult;
var
  data:ByteArray;
begin
  msg.opcode:=TWsOpcode(hdr.op);
  msg.closeCode:=0;
  data:=CopyPayload(payload,hdr.size,hdr.masked,hdr.key);
  if hdr.op=8 then begin
    if hdr.size=1 then exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Close frame with a 1-byte payload'));
    if hdr.size=0 then msg.closeCode:=WS_CLOSE_NO_STATUS
    else begin
      msg.closeCode:=(word(data[0]) shl 8) or data[1];
      if not IsValidCloseCode(msg.closeCode) then
        exit(Fail(WS_CLOSE_PROTOCOL_ERROR,'Invalid close code '+Conv.ToStr(msg.closeCode)));
      if (hdr.size>2) and not UTF8.IsValid(@data[2],hdr.size-2) then
        exit(Fail(WS_CLOSE_INVALID_DATA,'Close reason is not valid UTF-8'));
      data:=copy(data,2,hdr.size-2);
    end;
  end;
  msg.data:=data;
  result:=TWsParseResult.Message;
end;

function TWsParser.AddFragment(const hdr:TFrameHeader;payload:PByte;out msg:TWsMessage):TWsParseResult;
var
  newCap:integer;
begin
  result:=TWsParseResult.NeedMore;
  if hdr.op<>0 then begin
    fragActive:=true;
    fragOpcode:=TWsOpcode(hdr.op);
    fragSize:=0;
  end;
  if fragSize+hdr.size>length(fragData) then begin
    newCap:=Max(fragSize+hdr.size,length(fragData)*2);
    if newCap>maxMessageSize then newCap:=maxMessageSize;
    SetLength(fragData,newCap);
  end;
  if hdr.size>0 then begin
    move(payload^,fragData[fragSize],hdr.size);
    if hdr.masked then Unmask(@fragData[fragSize],hdr.size,hdr.key);
    inc(fragSize,hdr.size);
  end;
  if not hdr.fin then exit;
  SetLength(fragData,fragSize);
  if (fragOpcode=TWsOpcode.Text) and not UTF8.IsValid(pointer(fragData),fragSize) then
    exit(Fail(WS_CLOSE_INVALID_DATA,'Text message is not valid UTF-8'));
  msg.opcode:=fragOpcode;
  msg.closeCode:=0;
  msg.data:=fragData;
  fragData:=nil;
  fragSize:=0;
  fragActive:=false;
  result:=TWsParseResult.Message;
end;

function TWsParser.Next(var buf:TBuffer;out msg:TWsMessage):TWsParseResult;
var
  hdr:TFrameHeader;
  payload:PByte;
  data:ByteArray;
begin
  msg.opcode:=TWsOpcode.Binary;
  msg.data:=nil;
  msg.closeCode:=0;
  if failed then exit(TWsParseResult.Error);
  repeat
    result:=PeekFrame(buf,hdr);
    if result<>TWsParseResult.Message then exit;
    // the whole frame is here: consume it
    payload:=buf.readPos+hdr.hdrSize;
    buf.Skip(hdr.hdrSize+hdr.size);
    if hdr.op>=8 then exit(ControlMessage(hdr,payload,msg));
    if (hdr.op<>0) and hdr.fin then begin
      // the common case: a whole message in one frame, no reassembly
      data:=CopyPayload(payload,hdr.size,hdr.masked,hdr.key);
      if (hdr.op=1) and not UTF8.IsValid(pointer(data),hdr.size) then
        exit(Fail(WS_CLOSE_INVALID_DATA,'Text message is not valid UTF-8'));
      msg.opcode:=TWsOpcode(hdr.op);
      msg.data:=data;
      exit(TWsParseResult.Message);
    end;
    result:=AddFragment(hdr,payload,msg);
  until result<>TWsParseResult.NeedMore; // NeedMore: a middle fragment, go on with the next frame
end;

{ Frames }

function WsEncodeFrame(opcode:TWsOpcode;data:pointer;size:integer;masked:boolean;fin:boolean):ByteArray;
var
  pos:integer;
begin
  result:=nil;
  pos:=0;
  EncodeFrameTo(result,pos,opcode,data,size,masked,fin); // allocates exactly the frame size
end;

function WsEncodeFrame(opcode:TWsOpcode;const data:ByteArray;masked:boolean;fin:boolean):ByteArray;
begin
  result:=WsEncodeFrame(opcode,pointer(data),length(data),masked,fin);
end;

function WsEncodeFrame(opcode:TWsOpcode;const text:String8;masked:boolean;fin:boolean):ByteArray;
begin
  result:=WsEncodeFrame(opcode,pointer(text),length(text),masked,fin);
end;

function WsEncodeClose(code:word;const reason:String8;masked:boolean):ByteArray;
var
  payload:TCloseBuf;
  n:integer;
begin
  n:=ClosePayload(code,reason,payload);
  result:=WsEncodeFrame(TWsOpcode.Close,@payload,n,masked);
end;

{ Handshake }

function WsAcceptKey(const clientKey:String8):String8;
var
  digest:TSHA1Digest;
begin
  digest:=SHA1(clientKey+WS_GUID);
  result:=Conv.ToBase64(@digest,sizeof(digest));
end;

function WsNewClientKey:String8;
var
  key:array[0..3] of cardinal;
  i:integer;
begin
  for i:=0 to 3 do key[i]:=RandomDWord;
  result:=Conv.ToBase64(@key,sizeof(key));
end;

function WsClientRequest(const host,path,key:String8;const protocols,extraHeaders:String8):String8;
var
  uri:String8;
begin
  ASSERT((host.IndexOf(#13)=0) and (host.IndexOf(#10)=0) and (path.IndexOf(#13)=0) and
    (path.IndexOf(#10)=0) and (protocols.IndexOf(#13)=0) and (protocols.IndexOf(#10)=0),
    'CR/LF in a WebSocket request field');
  uri:=path;
  if uri='' then uri:='/';
  result:='GET '+uri+' HTTP/1.1'+CRLF+
    'Host: '+host+CRLF+
    'Upgrade: websocket'+CRLF+
    'Connection: Upgrade'+CRLF+
    'Sec-WebSocket-Key: '+key+CRLF+
    'Sec-WebSocket-Version: 13'+CRLF;
  if protocols<>'' then result:=result+'Sec-WebSocket-Protocol: '+protocols+CRLF;
  result:=result+extraHeaders+CRLF;
end;

function WsCheckRequest(const method,upgrade,connection,version,key:String8;out error:String8):boolean;
begin
  result:=false;
  if method<>'GET' then begin
    error:='405 Method Not Allowed';
    exit;
  end;
  error:='400 Bad Request';
  if not HasToken(upgrade,'websocket') then exit;
  if not HasToken(connection,'upgrade') then exit;
  if not IsValidClientKey(key.Trim) then exit;
  if version.Trim<>'13' then begin
    error:='426 Upgrade Required';
    exit;
  end;
  error:='';
  result:=true;
end;

function WsServerResponse(const clientKey:String8;const protocol:String8):String8;
begin
  result:='HTTP/1.1 101 Switching Protocols'+CRLF+
    'Upgrade: websocket'+CRLF+
    'Connection: Upgrade'+CRLF+
    'Sec-WebSocket-Accept: '+WsAcceptKey(clientKey.Trim)+CRLF;
  if protocol<>'' then result:=result+'Sec-WebSocket-Protocol: '+protocol+CRLF;
  result:=result+CRLF;
end;

function WsCheckResponse(var buf:TBuffer;const clientKey,protocols:String8;
  out protocol,error:String8):TWsHandshakeResult;
var
  p:PByte;
  avail,hdrSize,i,colon:integer;
  header,name,value:String8;
  lines,parts:Strings8;
  gotUpgrade,gotConnection,gotAccept,gotProtocol:boolean;
begin
  protocol:='';
  error:='';
  p:=buf.readPos;
  avail:=buf.BytesLeft;
  // find the end of the header within the limit, so the verdict doesn't depend on how it arrived
  hdrSize:=0;
  for i:=0 to Min(avail,MAX_RESPONSE_HEADER)-4 do
    if (p[i]=13) and (p[i+1]=10) and (p[i+2]=13) and (p[i+3]=10) then begin
      hdrSize:=i+4;
      break;
    end;
  if hdrSize=0 then begin
    if avail>=MAX_RESPONSE_HEADER then begin
      error:='Handshake response header is too long';
      exit(TWsHandshakeResult.Rejected);
    end;
    exit(TWsHandshakeResult.NeedMore);
  end;
  SetLength(header,hdrSize);
  move(p^,header[1],hdrSize);
  lines:=header.Split(#10);
  // status line: HTTP/1.1 101 Switching Protocols
  parts:=lines[0].Trim.Split(' ');
  if (length(parts)<2) or not parts[0].StartsWith('HTTP/1.') or (parts[1]<>'101') then begin
    error:='Server refused the upgrade: '+lines[0].Trim;
    exit(TWsHandshakeResult.Rejected);
  end;
  gotUpgrade:=false; gotConnection:=false; gotAccept:=false; gotProtocol:=false;
  for i:=1 to high(lines) do begin
    colon:=lines[i].IndexOf(':');
    if colon=0 then continue;
    name:=lines[i].Left(colon-1).Trim;
    value:=lines[i].Substr(colon+1).Trim;
    if name.Same('Upgrade') then gotUpgrade:=HasToken(value,'websocket')
    else if name.Same('Connection') then gotConnection:=HasToken(value,'upgrade')
    else if name.Same('Sec-WebSocket-Accept') then gotAccept:=value=WsAcceptKey(clientKey)
    else if name.Same('Sec-WebSocket-Protocol') then begin
      if gotProtocol then begin
        error:='Several Sec-WebSocket-Protocol headers in the response';
        exit(TWsHandshakeResult.Rejected);
      end;
      gotProtocol:=true;
      protocol:=value;
    end else if name.Same('Sec-WebSocket-Extensions') and (value<>'') then begin
      error:='Server selected an extension that was not requested: '+value;
      exit(TWsHandshakeResult.Rejected);
    end;
  end;
  if not gotUpgrade then error:='No "Upgrade: websocket" in the response'
  else if not gotConnection then error:='No "Connection: Upgrade" in the response'
  else if not gotAccept then error:='Wrong or missing Sec-WebSocket-Accept'
  else if gotProtocol and not HasExactToken(protocols,protocol) then
    error:='Server selected a subprotocol that was not offered: '+protocol;
  if error<>'' then exit(TWsHandshakeResult.Rejected);
  buf.Skip(hdrSize);
  result:=TWsHandshakeResult.Accepted;
end;

{ TWsSession }

function DefaultQueueLimit(maxMessageSize:integer):int64;
begin
  result:=4*(int64(maxMessageSize)+WS_MESSAGE_OVERHEAD);
end;

constructor TWsSession.Create(role:TWsRole;maxMessageSize:integer);
begin
  parser.Init(role,maxMessageSize);
  masked:=role=TWsRole.Client;
  fState:=TWsState.Open;
  fPingInterval:=0;
  fPongTimeout:=15000;
  fCloseTimeout:=5000;
  fMaxQueuedBytes:=DefaultQueueLimit(maxMessageSize);
end;

function TWsSession.GetMaxMessageSize:integer;
begin
  result:=parser.maxMessageSize;
end;

procedure TWsSession.SetMaxMessageSize(value:integer);
begin
  ASSERT(value>=0);
  parser.maxMessageSize:=value; // a message in progress is checked against it from the next frame
  fMaxQueuedBytes:=DefaultQueueLimit(value);
end;

procedure TWsSession.AddFrame(opcode:TWsOpcode;data:pointer;size:integer);
begin
  EncodeFrameTo(output,outputSize,opcode,data,size,masked,true);
end;

procedure TWsSession.AddClose(code:word;const reason:String8);
var
  payload:TCloseBuf;
  n:integer;
begin
  n:=ClosePayload(code,reason,payload);
  AddFrame(TWsOpcode.Close,@payload,n);
end;

procedure TWsSession.FlushPong;
begin
  if not pongPending then exit;
  pongPending:=false;
  // answered also while Closing: the peer's Close hasn't come yet
  if fState<>TWsState.Closed then AddFrame(TWsOpcode.Pong,pointer(pongData),length(pongData));
  pongData:=nil;
end;

procedure TWsSession.CloseWithError(code:word;const reason:String8);
begin
  if fState=TWsState.Open then begin
    FlushPong;
    AddClose(code,reason);
  end;
  SetClosed(code,reason);
end;

procedure TWsSession.Enqueue(const msg:TWsMessage);
var
  i:integer;
begin
  if inboxHead+inboxCount>=length(inbox) then begin
    // compact only when at least half of the array is free in front: amortized O(1)
    if (inboxHead>0) and (inboxHead>=length(inbox) div 2) then begin
      // records hold managed data, so assign instead of move
      for i:=0 to inboxCount-1 do inbox[i]:=inbox[inboxHead+i];
      for i:=inboxCount to inboxHead+inboxCount-1 do inbox[i].data:=nil;
      inboxHead:=0;
    end else
      SetLength(inbox,Max(4,length(inbox)*2));
  end;
  inbox[inboxHead+inboxCount]:=msg;
  inc(inboxCount);
  inc(fQueuedBytes,length(msg.data)+WS_MESSAGE_OVERHEAD);
end;

procedure TWsSession.SetClosed(code:word;const reason:String8);
begin
  fState:=TWsState.Closed;
  fCloseCode:=code;
  fCloseReason:=reason;
end;

procedure TWsSession.Feed(var buf:TBuffer;oneMessage:boolean);
var
  msg:TWsMessage;
  res:TWsParseResult;
begin
  if buf.BytesLeft>0 then dataSeen:=true;
  while fState<>TWsState.Closed do begin
    res:=parser.Next(buf,msg);
    if res=TWsParseResult.NeedMore then break;
    if res=TWsParseResult.Error then begin
      CloseWithError(parser.errorCode,parser.errorText);
      break;
    end;
    case msg.opcode of
      TWsOpcode.Text,TWsOpcode.Binary:
        // after our own Close (e.g. a policy close) nothing more reaches the application
        if fState=TWsState.Closing then continue
        else if fQueuedBytes+length(msg.data)+WS_MESSAGE_OVERHEAD>fMaxQueuedBytes then
          CloseWithError(WS_CLOSE_POLICY,'Receive queue overflow')
        else begin
          Enqueue(msg);
          if oneMessage then break;
        end;
      TWsOpcode.Ping:begin
        // one Pong per Feed, to the last Ping (RFC 6455 5.5.3 allows it): a Ping flood
        // can't make the output outgrow the input
        pongPending:=true;
        pongData:=msg.data;
      end;
      TWsOpcode.Close:begin
        if fState=TWsState.Open then begin
          // peer-initiated: echo its code, keep its code and reason
          FlushPong;
          AddClose(msg.closeCode,'');
          SetClosed(msg.closeCode,msg.Text);
        end else
          // the answer to our Close: the code and reason stay ours
          SetClosed(fCloseCode,fCloseReason);
      end;
    end;
  end;
  // nothing after the close handshake means anything: don't let it pile up in the transport
  if fState=TWsState.Closed then buf.Skip(buf.BytesLeft);
  FlushPong;
end;

function TWsSession.Receive(out msg:TWsMessage):boolean;
begin
  result:=inboxCount>0;
  if not result then exit;
  msg:=inbox[inboxHead];
  dec(fQueuedBytes,length(msg.data)+WS_MESSAGE_OVERHEAD);
  inbox[inboxHead].data:=nil;
  inc(inboxHead);
  dec(inboxCount);
  if inboxCount=0 then inboxHead:=0;
end;

procedure TWsSession.ConnectionLost(const reason:String8);
begin
  if fState<>TWsState.Closed then SetClosed(WS_CLOSE_ABNORMAL,reason);
end;

procedure TWsSession.Send(data:pointer;size:integer);
begin
  if fState=TWsState.Open then AddFrame(TWsOpcode.Binary,data,size);
end;

procedure TWsSession.Send(const data:ByteArray);
begin
  Send(pointer(data),length(data));
end;

procedure TWsSession.SendText(const text:String8);
begin
  ASSERT(UTF8.IsValid(text),'SendText: not valid UTF-8');
  if fState=TWsState.Open then AddFrame(TWsOpcode.Text,pointer(text),length(text));
end;

procedure TWsSession.Ping;
begin
  if fState=TWsState.Open then AddFrame(TWsOpcode.Ping,nil,0);
end;

procedure TWsSession.Close(code:word;const reason:String8);
begin
  if fState<>TWsState.Open then exit;
  code:=CheckedCloseCode(code);
  AddClose(code,reason);
  fState:=TWsState.Closing;
  fCloseCode:=code;
  fCloseReason:=reason;
  closeSent:=0; // the timeout starts at the next Tick
end;

function TWsSession.TakeOutput(out data:ByteArray):boolean;
begin
  result:=outputSize>0;
  if not result then begin
    data:=nil;
    exit;
  end;
  SetLength(output,outputSize);
  data:=output;
  output:=nil;
  outputSize:=0;
end;

procedure TWsSession.Tick(nowMS:int64);
begin
  if fState=TWsState.Closed then exit;
  if (lastReceived=0) or dataSeen then begin
    lastReceived:=nowMS;
    pingSent:=0;
    dataSeen:=false;
  end;
  if fState=TWsState.Closing then begin
    if closeSent=0 then closeSent:=nowMS
    else if nowMS-closeSent>=fCloseTimeout then
      SetClosed(WS_CLOSE_ABNORMAL,'No answer to Close');
    exit;
  end;
  if fPingInterval<=0 then exit;
  if pingSent=0 then begin
    if nowMS-lastReceived>=fPingInterval then begin
      Ping;
      pingSent:=nowMS;
    end;
  end else
  if nowMS-pingSent>=fPongTimeout then
    SetClosed(WS_CLOSE_ABNORMAL,'No answer to Ping');
end;

end.
