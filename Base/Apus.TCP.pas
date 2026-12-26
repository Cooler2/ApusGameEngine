// TCP client/server library: single-threaded, nonblocking.

// Copyright (C) 2023 Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.TCP;
interface
uses Apus.Socket, Apus.Core, Apus.Types;

type
 // This object is created on server side for each connected client.
 // It represents server-side endpoint of a client-server connection and should
 // store any client-related data.
 TTCPServerUser=class
  remoteIP:cardinal;
  remotePort:word;
  created:TDateTime; // when this object was created
  lastData:TDateTime; // when last data was received
  constructor Create; virtual; // virtual: enables polymorphic userClass.Create
  destructor Destroy; override;
  procedure SendData(const buf:TBuffer); // use this to send response
  procedure Disconnect;
  function Connected:boolean;
  function SendQueueSize:integer; // bytes queued for sending, not yet accepted by the socket
  procedure SetNoDelay(enable:boolean=true); // TCP_NODELAY: small messages go out at once
  // Override this to react on incoming data. Data read from buf may be unavailable next time,
  // so use Seek() to keep the current data if you to process later, when more data is available.
  procedure onDataReceived(var buf:TBuffer); virtual;
  procedure onConnected; virtual;
  procedure onDisconnected; virtual;
  function GetUserName:string; virtual; // return something to identify user
 protected
  procedure ProcessBufferedData; // resume a paused parser from the polling thread
 private
  sock:TNativeSocket;
  readPos,writePos:integer;
  data:ByteArray;
  sendBuf:ByteArray;
  sendReadPos,sendWritePos:integer;
  procedure FlushSendData;
  procedure ReadData; virtual; // Read data from socket
 end;

 TTCPServerUserClass=class of TTCPServerUser;

var
 // Log every transfer (Debug level, sizes and the first bytes in hex). Off by default:
 // with a busy connection (e.g. a WebSocket) it floods the log, and off it costs nothing.
 // Connections, disconnections and errors are logged regardless (Info and above).
 tcpLogTraffic:boolean=false;

type

 // TCP Server instance
 TTCPServer=class
  users:array of TTCPServerUser;
  // bindAll=false binds to localhost only (safe default, correct behind a reverse proxy);
  // bindAll=true binds INADDR_ANY to accept connections from any interface (production).
  constructor Create(listenPort:word;userClass:TTCPServerUserClass;bindAll:boolean=false);
  destructor Destroy; override;
  procedure Poll; // Call this periodically to keep the server running
 protected
  listenPort:word;
  sock:TNativeSocket;
  userClass:TTCPServerUserClass;
  function AcceptNewConnection:boolean;
  procedure ReadData;
 end;

 // TCP Client instance
 TTCPClient=class
  connected:boolean; // connection established?
  connecting:boolean; // trying to connect?
  disconnected:boolean; // true after an established connection was broken
  constructor Create;
  destructor Destroy; override;
  // If waitMS>=0 - Connect() will wait for connection and reset to disconnected state if failed
  // if waitMS<0 - Connect() may return immediately with connecting=true state
  procedure Connect(serverAddress:string;waitMS:integer=-1);
  procedure Disconnect;
  procedure Poll;
  procedure SendData(const buf:TBuffer);
  function SendQueueSize:integer; // bytes queued for sending, not yet accepted by the socket
  // TCP_NODELAY: small messages go out at once. Call once connected (e.g. in onConnect)
  procedure SetNoDelay(enable:boolean=true);
  // Methods to override
  procedure onConnect; virtual;
  procedure onDisconnect; virtual;
  procedure onDataReceived(var buf:TBuffer); virtual;
 protected
  sock:TNativeSocket;
  data:ByteArray;
  readPos,writePos:integer;
  sendBuf:ByteArray;
  sendReadPos,sendWritePos:integer;
  procedure FlushSendData;
 private
  session:cardinal; // callbacks may reconnect before the old Poll returns
 end;

implementation
uses SysUtils, Apus.Log, Apus.Conv;
{$IFNDEF FPC}
{$IFNDEF DELPHI}
  Define "DELPHI" symbol if you're using Delphi
{$ENDIF}
{$ENDIF}

const
 local_IP:cardinal=$7F000001; // localhost
 PAGE_SIZE = 30000;          // a buffer's consumed head is dropped once it is at least this big
 MAX_IDLE_BUFFER = 1 shl 20; // an empty buffer bigger than this is freed

procedure ResolveAddress(resolveAdr:String8;var resolvedIP:cardinal;var resolvedPort:word);
var
  i:integer;
  address:String8;
  port:word;
  ip:cardinal;
begin
  address:=ResolveAdr;
  port:=0;
  i:=pos(':',address);
  if (i>0) {or (pos('.',address)=0)} then  begin
   port:=Conv.ToInt(copy(address,i+1,length(address)-i));
   SetLength(address,i-1);
  end;
  if address<>'' then
   ip:=ResolveIPv4Address(address)
  else
   ip:=$FFFFFFFF;

  ResolveAdr:='';
  ResolvedIP:=ip;
  ResolvedPort:=port;
end;

{ TTCPServer }
constructor TTCPServer.Create(listenPort:word; userClass:TTCPServerUserClass; bindAll:boolean=false);
var
  addr:SOCKADDR_IN;
  res:integer;
  arg:cardinal;
begin
  self.listenPort:=listenPort;
  self.userClass:=userClass;
  // create main socket
  sock:=socket(PF_INET,SOCK_STREAM,IPPROTO_IP);
  if sock=INVALID_SOCKET then
    raise EError.Create('Invalid socket: '+Conv.ToStr(WSAGetLastError));
  // bind
  addr.sin_family:=PF_INET;
  addr.sin_port:=htons(listenPort);
  if bindAll then
    addr.sin_addr.S_addr:=htonl(0) // INADDR_ANY: accept on all interfaces
  else
    addr.sin_addr.S_addr:=htonl(local_IP);

  SetReuseAddr(sock);
  res:=bind(sock,PSockAddr(@addr),sizeof(addr));
  if res<>0 then raise EError.Create('Bind failed: '+Conv.ToStr(WSAGetLastError));

  arg:=1;
  if ioctlsocket(sock,longint(FIONBIO),arg)<>0 then
    raise EError.Create('Cannot make non-blocking socket');

  res:=listen(sock,SOMAXCONN);
  if res<>0 then raise EError.Create('Listen returned error '+Conv.ToStr(WSAGetLastError));
  Log.Msg('Server: Listening on port %d',[listenPort]);
end;

destructor TTCPServer.Destroy;
var
  i:integer;
begin
  for i:=0 to high(users) do begin
    users[i].Disconnect;
    users[i].Free;
  end;
  users:=nil;
  if sock<>0 then
    CloseSocket(sock);
  Log.Force('Server destroyed');
  inherited;
end;

procedure TTCPServer.Poll;
var
  i:integer;
begin
  while AcceptNewConnection do;
  ReadData;
  i:=0;
  while i<=high(users) do begin
   users[i].FlushSendData;
   if users[i].sock=0 then begin
     // User disconnected
     Log.Info('Client %s disconnected',[users[i].GetUserName]);
     users[i].Free;
     users[i]:=users[high(users)];
     SetLength(users,length(users)-1);
     continue;
   end;
   inc(i);
  end;
end;

function TTCPServer.AcceptNewConnection:boolean;
var
  s:TNativeSocket;
  res,n:integer;
  addr:SockAddr_IN;
  addrLen:integer;
  user:TTCPServerUser;
  arg:cardinal;
begin
    result:=false;
    addrlen:=sizeof(addr);
    s:=WSAAccept(sock,@addr,@addrlen,nil,0);
    if s=INVALID_SOCKET then begin
       res:=WSAGetLastError;
       if (res<>WSAEWOULDBLOCK) and (res<>WSAECONNREFUSED) then
         Log.Warn('ACCEPT failed with '+Conv.ToStr(res));
    end else begin
      // Unix accept() doesn't inherit O_NONBLOCK from the listening socket (Windows does):
      // a blocking socket would hang the whole server on a peer that doesn't read
      arg:=1;
      if ioctlsocket(s,longint(FIONBIO),arg)<>0 then begin
        Log.Warn('Cannot make an accepted socket non-blocking');
        CloseSocket(s);
        exit(true); // the next one may be fine
      end;
      // Success! Create new user
      user:=userClass.Create;
      user.sock:=s;
      user.remoteIP:=addr.sin_addr.S_addr;
      user.remotePort:=ntohs(addr.sin_port);
      n:=length(users);
      SetLength(users,n+1);
      users[n]:=user;
      Log.Info('Client connected: %s:%d ',[Conv.FormatIp(user.remoteIP),user.remotePort]);
      result:=true;
      try
        user.onConnected;
      except
        on e:Exception do Log.Warn('onConnected error: '+ExceptionMsg(e));
      end;
    end;
end;

procedure TTCPServer.ReadData;
var
  readSet:TFDSet;
  timeout:TTimeVal;
  i,j,u,uStart,res:integer;
begin
  readset.fd_count:=0;
  // Select sockets to read
  readset.fd_count:=0;
  uStart:=0;
  for i:=0 to High(users) do begin
    if users[i].sock=0 then continue;
    readset.fd_array[readset.fd_count]:=users[i].sock;
    inc(readset.fd_count);
    if (i=high(users)) or (readset.fd_count>=high(readset.fd_array)) then begin
      fillchar(timeout,sizeof(timeout),0);
      res:=select(0,@readset,nil,nil,@timeout);
      if res=SOCKET_ERROR then
        Log.Warn('Select error: '+Conv.ToStr(WSAGetLastError));

      if res>0 then // some sockets are ready
        for j:=0 to readset.fd_count-1 do
          for u:=uStart to i do
            if users[u].sock=readset.fd_array[j] then
              users[u].ReadData;

      readset.fd_count:=0; // continue
      uStart:=i+1;
    end;
  end;
end;

// Drop the consumed head data[0..readPos-1]. The rest is moved to the front only when it is
// not longer than the head, so each byte is moved O(1) times on average however the buffer
// is drained; an emptied big buffer is freed.
procedure CompactBuffer(var data:ByteArray;var readPos:integer;var writePos:integer);
var
  n:integer;
begin
  if readPos=writePos then begin
    readPos:=0;
    writePos:=0;
    if length(data)>MAX_IDLE_BUFFER then data:=nil;
    exit;
  end;
  n:=writePos-readPos;
  if (readPos<PAGE_SIZE) or (n>readPos) then exit;
  move(data[readPos],data[0],n);
  readPos:=0;
  writePos:=n;
end;

// Room for one more recv of up to 64 KB; grows by doubling
procedure ReserveRecv(var data:ByteArray;writePos:integer);
begin
  if length(data)<writePos+65536 then
    SetLength(data,Max(writePos+65536,length(data)*2));
end;

procedure QueueData(var queue:ByteArray;var writePos:integer;src:pointer;size:integer);
var
  newSize:integer;
begin
  if size<=0 then exit;
  if length(queue)<writePos+size then begin
    newSize:=length(queue)*2;
    if newSize<65536 then
      newSize:=65536;
    if newSize<writePos+size then
      newSize:=writePos+size;
    SetLength(queue,newSize);
  end;
  move(src^,queue[writePos],size);
  inc(writePos,size);
end;

{ TTCPServerUser }

constructor TTCPServerUser.Create;
begin
  created:=Now;
end;

destructor TTCPServerUser.Destroy;
begin
  onDisconnected;
  inherited;
end;

procedure TTCPServerUser.Disconnect;
begin
  if sock<>0 then CloseSocket(sock); // socket 0 is a valid descriptor (stdin) on POSIX
  sock:=0;
  sendReadPos:=0;
  sendWritePos:=0;
end;

function TTCPServerUser.Connected:boolean;
begin
  result:=sock<>0;
end;

function TTCPServerUser.SendQueueSize:integer;
begin
  result:=sendWritePos-sendReadPos;
end;

procedure TTCPServerUser.SetNoDelay(enable:boolean);
begin
  if (sock<>0) and not SetTcpNoDelay(sock,enable) then
    Log.Warn('User %s: TCP_NODELAY failed: %d',[GetUserName,WSAGetLastError]);
end;

function TTCPServerUser.GetUserName:string;
begin
  result:=Conv.FormatIp(remoteIP)+':'+Conv.ToStr(remotePort);
end;

procedure TTCPServerUser.onConnected;
begin
end;

procedure TTCPServerUser.onDataReceived(var buf:TBuffer);
begin
end;

procedure TTCPServerUser.onDisconnected;
begin
end;

procedure TTCPServerUser.ProcessBufferedData;
var
  buf:TBuffer;
begin
  if (sock=0) or (readPos=writePos) then exit;
  buf.CreateFrom(data[readPos],writePos-readPos);
  try
    onDataReceived(buf);
    inc(readPos,buf.CurrentPos);
  except
    on e:Exception do begin
      Log.Warn('User %s onReceive error: '+ExceptionMsg(e),[GetUserName]);
      CloseSocket(sock);
      sock:=0;
      Log.Warn('User %s disconnected',[GetUserName]);
    end;
  end;
  CompactBuffer(data,readPos,writePos);
end;

procedure TTCPServerUser.ReadData;
var
  res:integer;
begin
  ReserveRecv(data,writePos);
  res:=recv(sock,data[writePos],length(data)-writePos,0);
  if res>0 then begin
    if tcpLogTraffic then
      Log.Debug('User %s sent %d bytes: %s',[GetUserName,res,Conv.HexDump(@data[writePos],Min(res,16))]);
    lastData:=Now;
    inc(writePos,res);
    ProcessBufferedData;
  end else
  if res=0 then begin
    Log.Info('Client %s closed connection',[GetUserName]);
    CloseSocket(sock);
    sock:=0;
  end else begin
    // typically a reset by the peer: routine for a server, no reason to flush the log
    Log.Info('User %s RECV error %d',[GetUserName,WSAGetLastError]);
    CloseSocket(sock);
    sock:=0;
  end;
end;

procedure TTCPServerUser.FlushSendData;
var
  res:integer;
begin
  while (sock<>0) and (sendReadPos<sendWritePos) do begin
    res:=Send(sock,sendBuf[sendReadPos],sendWritePos-sendReadPos,0);
    if res=SOCKET_ERROR then begin
      res:=WSAGetLastError;
      if res=WSAEWOULDBLOCK then break; // the socket is full: compact below, send later
      Log.Info('User %s send error %d, socket closed',[GetUserName,res]);
      CloseSocket(sock);
      sock:=0;
      exit;
    end;
    if res<=0 then begin
      Log.Info('Socket closed while sending to user %s',[GetUserName]);
      CloseSocket(sock);
      sock:=0;
      exit;
    end;
    inc(sendReadPos,res);
  end;
  CompactBuffer(sendBuf,sendReadPos,sendWritePos);
end;

procedure TTCPServerUser.SendData(const buf:TBuffer);
var
  res:integer;
begin
  if sock=0 then begin
    Log.Info('Trying to send to unconnected user %s',[GetUserName]);
    exit;
  end;
  if tcpLogTraffic then
    Log.Debug('Sending %d bytes to user %s: %s',[buf.size,GetUserName,Conv.HexDump(buf.data,Min(16,buf.size))]);
  if (sendReadPos=sendWritePos) and (buf.size>0) then begin
    res:=Send(sock,buf.data^,buf.size,0);
    if res=buf.size then exit;
    if res=SOCKET_ERROR then begin
      res:=WSAGetLastError;
      if res<>WSAEWOULDBLOCK then begin
        Log.Info('User %s send error %d, socket closed',[GetUserName,res]);
        CloseSocket(sock);
        sock:=0;
      end;
      res:=0;
    end;
    if res<0 then res:=0;
    if res>buf.size then res:=buf.size;
    QueueData(sendBuf,sendWritePos,@buf.data[res],buf.size-res);
    FlushSendData;
    exit;
  end;
  QueueData(sendBuf,sendWritePos,buf.data,buf.size);
  FlushSendData;
end;

{ TTCPClient }

constructor TTCPClient.Create;
begin
  connected:=false;
end;

destructor TTCPClient.Destroy;
begin
  if sock<>0 then Disconnect;
  inherited;
end;

procedure TTCPClient.Connect(serverAddress:string;waitMS:integer=-1);
var
  addr:SOCKADDR_IN;
  res:integer;
  arg:cardinal;
  ip:cardinal;
  port:word;
  time:int64;
begin
  if connected or connecting then raise EError.Create('Client already connected or connecting');
  inc(session);
  readPos:=0;
  writePos:=0;
  sendReadPos:=0;
  sendWritePos:=0;
  ResolveAddress(String8(serverAddress),ip,port);
  Log.Info('Connecting to '+serverAddress);
  // create main socket
  sock:=socket(PF_INET,SOCK_STREAM,IPPROTO_IP);
  if sock=INVALID_SOCKET then
    raise EError.Create('Invalid socket: '+Conv.ToStr(WSAGetLastError));

  arg:=1;
  if ioctlsocket(sock,longint(FIONBIO),arg)<>0 then begin
    CloseSocket(sock);
    sock:=0;
    raise EError.Create('Cannot make non-blocking socket');
  end;
  Log.Info('Address resolved: %s:%d',[Conv.FormatIp(ip),port]);
  addr.sin_family:=PF_INET;
  addr.sin_port:=htons(port);
  addr.sin_addr.S_addr:=ip; // Address already correct

  connecting:=true;
  disconnected:=false;
  res:=SocketConnect(sock,TSockAddr(addr),sizeof(addr));
  if (res<>0) then begin
   res:=WSAGetLastError;
   if (res<>WSAEWOULDBLOCK) and (res<>WSAEINPROGRESS) then begin
    connecting:=false;
    CloseSocket(sock);
    sock:=0;
    raise EError.Create('Connect error '+Conv.ToStr(res));
   end;
  end else begin
   connected:=true;
   connecting:=false;
   onConnect;
  end;
  if waitMS<0 then exit;
  time:=CoreTime.Ticks+waitMS;
  repeat
   Sleep(1);
   Poll;
   if connected or not connecting then exit;
  until CoreTime.Ticks>=time;
  // Failed to connect
  Log.Warn('Connection failed');
  connecting:=false;
  if sock<>0 then begin
   CloseSocket(sock);
   sock:=0;
  end;
end;

procedure TTCPClient.Disconnect;
begin
  if sock=0 then exit;
  CloseSocket(sock);
  sock:=0;
  // also after a send error: Poll must not read socket 0 and report the loss a second time
  connected:=false;
  connecting:=false;
  sendReadPos:=0;
  sendWritePos:=0;
  disconnected:=true;
  Log.Info('Disconnected');
  onDisconnect;
end;

procedure TTCPClient.Poll;
var
  res:integer;
  buf:TBuffer;
  writeSet,errorSet:TFdSet;
  timeout:TTimeVal;
  current:cardinal;
begin
  current:=session;
  if connecting and not connected then begin
    // Check for connection
    writeSet.fd_count:=1;
    writeSet.fd_array[0]:=sock;
    errorSet.fd_count:=1;
    errorSet.fd_array[0]:=sock;
    fillchar(timeout,sizeof(timeout),0);
    res:=select(0,nil,@writeSet,@errorSet,@timeout);
    if res=SOCKET_ERROR then
      raise EWarning.Create('Select 1 error: '+Conv.ToStr(WSAGetLastError));
    if errorSet.fd_count>0 then begin
      Log.Warn('Connection failed because of error!');
      connecting:=false;
      CloseSocket(sock);
      sock:=0;
      exit;
    end;
    if writeSet.fd_count>0 then begin
      connected:=true;
      connecting:=false;
      onConnect;
    end;
  end;
  if not connected or (session<>current) then exit;
  if sendReadPos<sendWritePos then begin
    FlushSendData;
    if not connected or (session<>current) then exit;
  end;
  ReserveRecv(data,writePos);
  res:=recv(sock,data[writePos],length(data)-writePos,0);
  if res=SOCKET_ERROR then begin
    res:=WSAGetLastError;
    if res<>WSAEWOULDBLOCK then begin
      Log.Warn('Socket read error: %d',[res]);
      Disconnect;
    end;
    exit;
  end;
  if res>0 then begin
    // Some data received
    if tcpLogTraffic then
      Log.Debug('Received %d bytes: %s',[res,Conv.HexDump(@data[writePos],Min(res,16))]);
    inc(writePos,res);
    buf.CreateFrom(data[readPos],writePos-readPos);
    try
      onDataReceived(buf);
      if session=current then inc(readPos,buf.CurrentPos);
    except
      on e:Exception do Log.Warn('onReceive error: '+ExceptionMsg(e));
    end;
    if session=current then CompactBuffer(data,readPos,writePos);
  end else
  if res=0 then begin
    Log.Msg('Server closed connection');
    Disconnect;
  end;
end;

procedure TTCPClient.FlushSendData;
var
  res:integer;
begin
  while (sock<>0) and (sendReadPos<sendWritePos) do begin
    res:=Send(sock,sendBuf[sendReadPos],sendWritePos-sendReadPos,0);
    if res=SOCKET_ERROR then begin
      res:=WSAGetLastError;
      if res=WSAEWOULDBLOCK then break; // the socket is full: compact below, send later
      Log.Warn('Send error: '+Conv.ToStr(res));
      Disconnect;
      exit;
    end;
    if res<=0 then begin
      Disconnect;
      exit;
    end;
    inc(sendReadPos,res);
  end;
  CompactBuffer(sendBuf,sendReadPos,sendWritePos);
end;

procedure TTCPClient.SendData(const buf:TBuffer);
var
  res:integer;
begin
  if not connected then exit; // the connection broke: Poll reports it with onDisconnect
  if (sendReadPos=sendWritePos) and (buf.size>0) then begin
    res:=Send(sock,buf.data^,buf.size,0);
    if res=buf.size then exit;
    if res=SOCKET_ERROR then begin
      res:=WSAGetLastError;
      if res<>WSAEWOULDBLOCK then begin
        Log.Warn('Send error: '+Conv.ToStr(res));
        Disconnect;
        exit;
      end;
      res:=0;
    end;
    if res<0 then res:=0;
    if res>buf.size then res:=buf.size;
    QueueData(sendBuf,sendWritePos,@buf.data[res],buf.size-res);
    FlushSendData;
    exit;
  end;
  QueueData(sendBuf,sendWritePos,buf.data,buf.size);
  FlushSendData;
end;

function TTCPClient.SendQueueSize:integer;
begin
  result:=sendWritePos-sendReadPos;
end;

procedure TTCPClient.SetNoDelay(enable:boolean);
begin
  if (sock<>0) and not SetTcpNoDelay(sock,enable) then
    Log.Warn('TCP_NODELAY failed: %d',[WSAGetLastError]);
end;

procedure TTCPClient.onDataReceived(var buf: TBuffer);
begin
end;

procedure TTCPClient.onConnect;
begin
end;

procedure TTCPClient.onDisconnect;
begin
end;

end.
