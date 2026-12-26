// Socket wrapper and cross-platform compatibility layer for Delphi and FPC

// Provides a common low-level facade over Windows WinSock2 and FPC Unix
// sockets: address/descriptor types, BSD-style operations, IPv4 resolution,
// byte-order helpers, and a small non-blocking TSocket record. On Windows the
// module also owns WinSock initialization and cleanup.

// Copyright (C) 2023 Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.Socket;
interface
uses
{$IFDEF MSWINDOWS}
  Windows, WinSock2,
{$ELSE}
  {$IFDEF UNIX}
  BaseUnix, Sockets,
  {$IFDEF DARWIN}NetDB,{$ELSE}CNetDB,{$ENDIF}
  {$ENDIF}
{$ENDIF}
  Apus.Core;

const
 LOCAL_IP = $7F000001; // localhost = 127.0.0.1
 INVALID_SOCKET = {$IFDEF MSWINDOWS}WinSock2.INVALID_SOCKET{$ELSE}-1{$ENDIF};
 SOCKET_ERROR = {$IFDEF MSWINDOWS}WinSock2.SOCKET_ERROR{$ELSE}-1{$ENDIF};
 WSAEWOULDBLOCK = {$IFDEF MSWINDOWS}WinSock2.WSAEWOULDBLOCK{$ELSE}ESockEWOULDBLOCK{$ENDIF};
 // a non-blocking connect() reports "in progress" differently per platform
 WSAEINPROGRESS = {$IFDEF MSWINDOWS}WinSock2.WSAEWOULDBLOCK{$ELSE}ESysEINPROGRESS{$ENDIF};
 WSAECONNREFUSED = {$IFDEF MSWINDOWS}WinSock2.WSAECONNREFUSED{$ELSE}ESysECONNREFUSED{$ENDIF};
 PF_INET = {$IFDEF MSWINDOWS}WinSock2.PF_INET{$ELSE}Sockets.PF_INET{$ENDIF};
 SOCK_STREAM = {$IFDEF MSWINDOWS}WinSock2.SOCK_STREAM{$ELSE}Sockets.SOCK_STREAM{$ENDIF};
 SOCK_DGRAM = {$IFDEF MSWINDOWS}WinSock2.SOCK_DGRAM{$ELSE}Sockets.SOCK_DGRAM{$ENDIF};
 IPPROTO_IP = {$IFDEF MSWINDOWS}WinSock2.IPPROTO_IP{$ELSE}Sockets.IPPROTO_IP{$ENDIF};
 SOMAXCONN = {$IFDEF MSWINDOWS}WinSock2.SOMAXCONN{$ELSE}Sockets.SOMAXCONN{$ENDIF};
 FIONBIO = {$IFDEF MSWINDOWS}WinSock2.FIONBIO{$ELSE}0{$ENDIF};

type
 TNativeSocket = {$IFDEF MSWINDOWS}
   WinSock2.TSocket;
 {$ELSE}
   Sockets.TSocket;
 {$ENDIF}
 PSockAddr = {$IFDEF MSWINDOWS}WinSock2.PSockAddr{$ELSE}Sockets.PSockAddr{$ENDIF};
 TSockAddr = {$IFDEF MSWINDOWS}WinSock2.TSockAddr{$ELSE}Sockets.TSockAddr{$ENDIF};
 SOCKADDR_IN = {$IFDEF MSWINDOWS}WinSock2.SOCKADDR_IN{$ELSE}Sockets.sockaddr_in{$ENDIF};
 TTimeVal = {$IFDEF MSWINDOWS}WinSock2.TTimeVal{$ELSE}BaseUnix.TTimeVal{$ENDIF};
 PTimeVal = {$IFDEF MSWINDOWS}WinSock2.PTimeVal{$ELSE}BaseUnix.PTimeVal{$ENDIF};

 {$IFDEF MSWINDOWS}
 TFDSet = WinSock2.TFDSet;
 PFDSet = WinSock2.PFDSet;
 {$ELSE}
 TFDSet = record
   fd_count: LongInt;
   fd_array: array[0..63] of TNativeSocket;
 end;
 PFDSet = ^TFDSet;
 {$ENDIF}

 {$SCOPEDENUMS ON}
 TSocketProto = (TCP, UDP);

 // BSD socket API wrapper
 TSocket=record
   sock:TNativeSocket;
   lastError:integer;
   constructor Create(protocol:TSocketProto);
   function Bind(port:word;ip:cardinal=LOCAL_IP):boolean;
   function Listen:integer;
   // True only for a new non-blocking socket. On false see lastError (including WSAEWOULDBLOCK).
   function Accept(out newSocket:TSocket):boolean;
   // UDP: send a datagram to ip:port (ip in network byte order, port in host order).
   // false if it wasn't sent whole, see lastError
   function SendTo(ip:cardinal;port:word;const buf;size:integer):boolean;
   // UDP: receive a datagram, size: buffer size in, datagram size out; ip:port of the sender
   // as in SendTo. false if there is no datagram (lastError=WSAEWOULDBLOCK) or on error.
   // A datagram longer than the buffer is dropped on Windows and truncated on Unix:
   // use a buffer longer than any expected datagram
   function ReceiveFrom(var ip:cardinal;var port:word;var buf;var size:integer):boolean;
   procedure Close;
 end;

function socket(domain, xtype, protocol: LongInt): TNativeSocket;
function bind(s: TNativeSocket; name: PSockAddr; namelen: LongInt): LongInt;
function listen(s: TNativeSocket; backlog: LongInt): LongInt;
function accept(s: TNativeSocket; addr: PSockAddr; addrlen: PLongInt): TNativeSocket;
function recv(s: TNativeSocket; var buf; len: NativeUInt; flags: LongInt): LongInt;
function send(s: TNativeSocket; const buf; len: NativeUInt; flags: LongInt): LongInt;
// Datagram I/O. recvfrom returns the source address and updates addrlen.
// Both calls return the transferred size or SOCKET_ERROR (see WSAGetLastError).
function recvfrom(s:TNativeSocket;var buf;len:LongInt;addr:PSockAddr;var addrlen:LongInt):LongInt;
function sendto(s:TNativeSocket;const buf;len:LongInt;addr:PSockAddr;addrlen:LongInt):LongInt;
function ioctlsocket(s: TNativeSocket; cmd: LongInt; var arg: Cardinal): LongInt;
function select(nfds: LongInt; readfds, writefds, exceptfds: PFDSet; timeout: PTimeVal): LongInt;
function WSAGetLastError: LongInt;
function WSAAccept(s: TNativeSocket; addr: PSockAddr; addrlen: PLongInt; lpfnCondition: Pointer; dwCallbackData: UIntPtr): TNativeSocket;
function SocketConnect(s: TNativeSocket; const addr: TSockAddr; namelen: LongInt): LongInt;
function CloseSocket(s: TNativeSocket): LongInt;
function htons(value: Word): Word;
function ntohs(value: Word): Word;
function htonl(value: Cardinal): Cardinal;
function ResolveIPv4Address(address:String8):cardinal;
// TCP_NODELAY: send small writes at once instead of coalescing them (Nagle's algorithm), which
// with delayed ACK holds small messages back for tens of milliseconds. false if it failed
function SetTcpNoDelay(s:TNativeSocket;enable:boolean):boolean;
// SO_REUSEADDR on Unix: a listening socket may bind its port while connections from the
// previous run sit in TIME_WAIT. No-op on Windows: there the option lets another process
// take a port in use, and TIME_WAIT doesn't block bind anyway
function SetReuseAddr(s:TNativeSocket):boolean;
// SO_BROADCAST: allow sending UDP datagrams to a broadcast address. false if it failed
function SetBroadcast(s:TNativeSocket;enable:boolean):boolean;

implementation
uses Apus.Conv;

{$IFDEF MSWINDOWS}
// many routines have different declaration in different WinSock2 import units
function _bind(s:TNativeSocket; name:PSockAddr; namelen:Integer): Integer; stdcall; external 'ws2_32.dll' name 'bind';
function _connect(s:TNativeSocket; name:PSockAddr; namelen:Integer): Integer; stdcall; external 'ws2_32.dll' name 'connect';
function _WSAAccept(s:TNativeSocket; addr:PSockAddr; addrlen:PLongint; lpfnCondition:Pointer; dwCallbackData:UIntPtr):TNativeSocket; stdcall; external 'ws2_32.dll' name 'WSAAccept';
function _recvfrom(s:TNativeSocket;buf:Pointer;len,flags:Integer;addr:PSockAddr;var addrlen:Integer):Integer; stdcall; external 'ws2_32.dll' name 'recvfrom';
function _sendto(s:TNativeSocket;buf:Pointer;len,flags:Integer;addr:PSockAddr;addrlen:Integer):Integer; stdcall; external 'ws2_32.dll' name 'sendto';
function _setsockopt(s:TNativeSocket; level,optname:Integer; optval:Pointer; optlen:Integer):Integer; stdcall; external 'ws2_32.dll' name 'setsockopt';
{$ENDIF}

function socket(domain, xtype, protocol: LongInt): TNativeSocket;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.socket(domain,xtype,protocol);
  {$ELSE}
  result:=fpSocket(domain,xtype,protocol);
  {$ENDIF}
end;

function bind(s: TNativeSocket; name: PSockAddr; namelen: LongInt): LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=_bind(s,name,namelen);
  {$ELSE}
  result:=fpBind(s,name,namelen);
  {$ENDIF}
end;

function listen(s: TNativeSocket; backlog: LongInt): LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.listen(s,backlog);
  {$ELSE}
  result:=fpListen(s,backlog);
  {$ENDIF}
end;

function accept(s: TNativeSocket; addr: PSockAddr; addrlen: PLongInt): TNativeSocket;
{$IFNDEF MSWINDOWS}
var
  len: TSockLen;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.accept(s,addr,PInt(addrlen));
  {$ELSE}
  len:=addrlen^;
  result:=fpAccept(s,addr,@len);
  addrlen^:=len;
  {$ENDIF}
end;

function recv(s: TNativeSocket; var buf; len: NativeUInt; flags: LongInt): LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.recv(s,buf,len,flags);
  {$ELSE}
  result:=fpRecv(s,@buf,len,flags);
  {$ENDIF}
end;

function send(s: TNativeSocket; const buf; len: NativeUInt; flags: LongInt): LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.send(s,buf,len,flags);
  {$ELSE}
  result:=fpSend(s,@buf,len,flags);
  {$ENDIF}
end;

function recvfrom(s:TNativeSocket;var buf;len:LongInt;addr:PSockAddr;var addrlen:LongInt):LongInt;
{$IFNDEF MSWINDOWS}
var
  size:TSockLen;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  result:=_recvfrom(s,@buf,len,0,addr,addrlen);
  {$ELSE}
  size:=addrlen;
  result:=fpRecvFrom(s,@buf,len,0,addr,@size);
  addrlen:=size;
  {$ENDIF}
end;

function sendto(s:TNativeSocket;const buf;len:LongInt;addr:PSockAddr;addrlen:LongInt):LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=_sendto(s,@buf,len,0,addr,addrlen);
  {$ELSE}
  result:=fpSendTo(s,@buf,len,0,addr,addrlen);
  {$ENDIF}
end;

function ioctlsocket(s: TNativeSocket; cmd: LongInt; var arg: Cardinal): LongInt;
{$IFNDEF MSWINDOWS}
var
  flags: LongInt;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.ioctlsocket(s,cmd,arg);
  {$ELSE}
  flags:=fpFcntl(s,F_GETFL,0);
  if flags<0 then exit(SOCKET_ERROR);
  if arg<>0 then
    flags:=flags or O_NONBLOCK
  else
    flags:=flags and not O_NONBLOCK;
  result:=fpFcntl(s,F_SETFL,flags);
  {$ENDIF}
end;

{$IFNDEF MSWINDOWS}
procedure BuildFdSet(src: PFDSet; var dst: BaseUnix.TFDSet; var maxfd: LongInt);
var
  i: Integer;
begin
  fpFD_ZERO(dst);
  if src=nil then exit;
  for i:=0 to src^.fd_count-1 do begin
    fpFD_SET(src^.fd_array[i],dst);
    if src^.fd_array[i]>maxfd then maxfd:=src^.fd_array[i];
  end;
end;

procedure FilterFdSet(var dst: TFDSet; const src: BaseUnix.TFDSet);
var
  i,n: Integer;
begin
  n:=0;
  for i:=0 to dst.fd_count-1 do
    if fpFD_ISSET(dst.fd_array[i],src)<>0 then begin
      dst.fd_array[n]:=dst.fd_array[i];
      inc(n);
    end;
  dst.fd_count:=n;
end;
{$ENDIF}

function select(nfds: LongInt; readfds, writefds, exceptfds: PFDSet; timeout: PTimeVal): LongInt;
{$IFNDEF MSWINDOWS}
var
  readSet,writeSet,exceptSet: BaseUnix.TFDSet;
  readPtr,writePtr,exceptPtr: BaseUnix.PFDSet;
  maxfd: LongInt;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.select(nfds,readfds,writefds,exceptfds,timeout);
  {$ELSE}
  maxfd:=-1;
  readPtr:=nil;
  writePtr:=nil;
  exceptPtr:=nil;
  if readfds<>nil then begin
    BuildFdSet(readfds,readSet,maxfd);
    readPtr:=@readSet;
  end;
  if writefds<>nil then begin
    BuildFdSet(writefds,writeSet,maxfd);
    writePtr:=@writeSet;
  end;
  if exceptfds<>nil then begin
    BuildFdSet(exceptfds,exceptSet,maxfd);
    exceptPtr:=@exceptSet;
  end;
  if nfds<=0 then nfds:=maxfd+1;
  result:=fpSelect(nfds,readPtr,writePtr,exceptPtr,timeout);
  if result>0 then begin
    if readfds<>nil then FilterFdSet(readfds^,readSet);
    if writefds<>nil then FilterFdSet(writefds^,writeSet);
    if exceptfds<>nil then FilterFdSet(exceptfds^,exceptSet);
  end else begin
    if readfds<>nil then readfds^.fd_count:=0;
    if writefds<>nil then writefds^.fd_count:=0;
    if exceptfds<>nil then exceptfds^.fd_count:=0;
  end;
  {$ENDIF}
end;

function WSAGetLastError: LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.WSAGetLastError;
  {$ELSE}
  result:=SocketError;
  {$ENDIF}
end;

function WSAAccept(s: TNativeSocket; addr: PSockAddr; addrlen: PLongInt; lpfnCondition: Pointer; dwCallbackData: UIntPtr): TNativeSocket;
begin
  {$IFDEF MSWINDOWS}
  result:=_WSAAccept(s,addr,addrlen,lpfnCondition,dwCallbackData);
  {$ELSE}
  result:=accept(s,addr,addrlen);
  {$ENDIF}
end;

function SocketConnect(s: TNativeSocket; const addr: TSockAddr; namelen: LongInt): LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=_connect(s,PSockAddr(@addr),namelen);
  {$ELSE}
  result:=fpConnect(s,@addr,namelen);
  {$ENDIF}
end;

function CloseSocket(s: TNativeSocket): LongInt;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.CloseSocket(s);
  {$ELSE}
  result:=fpClose(s);
  {$ENDIF}
end;

function htons(value: Word): Word;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.htons(value);
  {$ELSE}
  result:=Sockets.htons(value);
  {$ENDIF}
end;

function ntohs(value: Word): Word;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.ntohs(value);
  {$ELSE}
  result:=Sockets.ntohs(value);
  {$ENDIF}
end;

function htonl(value: Cardinal): Cardinal;
begin
  {$IFDEF MSWINDOWS}
  result:=WinSock2.htonl(value);
  {$ELSE}
  result:=Sockets.htonl(value);
  {$ENDIF}
end;

{$IF DEFINED(UNIX) AND NOT DEFINED(DARWIN)}
var
  // libc gethostbyname returns a shared static buffer, so lookups must not overlap
  resolveLock:integer=0;
{$ENDIF}

function SetTcpNoDelay(s:TNativeSocket;enable:boolean):boolean;
const
  SOL_TCP = 6;     // IPPROTO_TCP, the same on Windows, Linux, macOS, Android
  NO_DELAY = 1;    // TCP_NODELAY, the same there too
var
  value:LongInt;
begin
  value:=ord(enable);
  {$IFDEF MSWINDOWS}
  result:=_setsockopt(s,SOL_TCP,NO_DELAY,@value,sizeof(value))=0;
  {$ELSE}
  result:=fpSetSockOpt(s,SOL_TCP,NO_DELAY,@value,sizeof(value))=0;
  {$ENDIF}
end;

function SetReuseAddr(s:TNativeSocket):boolean;
{$IFNDEF MSWINDOWS}
var
  value:LongInt;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  result:=true;
  {$ELSE}
  value:=1;
  result:=fpSetSockOpt(s,SOL_SOCKET,SO_REUSEADDR,@value,sizeof(value))=0;
  {$ENDIF}
end;

function SetBroadcast(s:TNativeSocket;enable:boolean):boolean;
var
  value:LongInt;
begin
  value:=ord(enable);
  {$IFDEF MSWINDOWS}
  result:=_setsockopt(s,SOL_SOCKET,SO_BROADCAST,@value,sizeof(value))=0;
  {$ELSE}
  result:=fpSetSockOpt(s,SOL_SOCKET,SO_BROADCAST,@value,sizeof(value))=0;
  {$ENDIF}
end;

function ResolveIPv4Address(address:String8):cardinal;
var
  {$IFDEF DARWIN}
  hostEntry:NetDB.THostEntry;
  {$ELSE}
  h: PHostEnt;
  {$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  address:=address+#0;
  result:=WinSock2.inet_addr(@address[1]);
  if result<>Cardinal(INADDR_NONE) then exit;
  h:=WinSock2.GetHostByName(@address[1]);
  if h<>nil then
    move(h^.h_addr^[0],result,4)
  else
    result:=0;
  {$ELSE}
  result:=StrToNetAddr(address).s_addr; // no trailing #0 here: StrToNetAddr rejects it
  if result<>0 then exit;
  {$IFDEF DARWIN}
  if NetDB.GetHostByName(address,hostEntry) then
    result:=hostEntry.Addr.s_addr
  else
    result:=0;
  {$ELSE}
  address:=address+#0;
  SpinLock(resolveLock);
  try
    h:=CNetDB.GetHostByName(@address[1]);
    if (h<>nil) and (h^.h_addr_list<>nil) and (h^.h_addr_list^<>nil) then
      move(h^.h_addr_list^^,result,4)
    else
      result:=0;
  finally
    SpinUnlock(resolveLock);
  end;
  {$ENDIF}
  {$ENDIF}
end;

constructor TSocket.Create(protocol:TSocketProto);
var
 proto:integer;
 arg:cardinal;
begin
 case protocol of
  TSocketProto.TCP:proto:=SOCK_STREAM;
  TSocketProto.UDP:proto:=SOCK_DGRAM;
 end;
 sock:=socket(PF_INET,proto,IPPROTO_IP);
 if sock=INVALID_SOCKET then
   raise EError.Create('Invalid socket: '+Conv.ToStr(LastError));

 arg:=1;
 if ioctlsocket(sock,longint(FIONBIO),arg)<>0 then
   raise EError.Create('Cannot make non-blocking socket');
end;

function TSocket.Bind(port:word;ip:cardinal=LOCAL_IP):boolean;
var
 addr:SOCKADDR_IN;
 res:integer;
begin
 result:=true;
 addr.sin_family:=PF_INET;
 addr.sin_port:=htons(port);
 addr.sin_addr.S_addr:=htonl(ip);
 res:=Apus.Socket.bind(sock,PSockAddr(@addr),sizeof(addr));
 if res<>0 then begin
   lastError:=WSAGetLastError;
   result:=false;
 end;
end;

function TSocket.Accept(out newSocket:TSocket):boolean;
var
 s:TNativeSocket;
 addr:SockAddr_IN;
 addrLen:integer;
 arg:cardinal;
begin
 newSocket.sock:=INVALID_SOCKET;
 newSocket.lastError:=0;
 addrlen:=sizeof(addr);
 s:=WSAAccept(sock,@addr,@addrlen,nil,0);
 if s=INVALID_SOCKET then begin
  lastError:=WSAGetLastError;
  exit(false);
 end;
 // Unix accept() doesn't inherit O_NONBLOCK from the listening socket.
 arg:=1;
 if ioctlsocket(s,longint(FIONBIO),arg)<>0 then begin
  lastError:=WSAGetLastError;
  CloseSocket(s);
  exit(false);
 end;
 newSocket.sock:=s;
 lastError:=0;
 result:=true;
end;

function TSocket.SendTo(ip:cardinal;port:word;const buf;size:integer):boolean;
var
 addr:SOCKADDR_IN;
 res:integer;
begin
 fillchar(addr,sizeof(addr),0);
 addr.sin_family:=PF_INET;
 addr.sin_port:=htons(port);
 addr.sin_addr.S_addr:=ip;
 res:=Apus.Socket.sendto(sock,buf,size,PSockAddr(@addr),sizeof(addr));
 result:=res=size;
 if res<0 then lastError:=WSAGetLastError
  else lastError:=0;
end;

function TSocket.ReceiveFrom(var ip:cardinal;var port:word;var buf;var size:integer):boolean;
var
 addr:SOCKADDR_IN;
 addrLen,res:LongInt;
begin
 repeat
  addrLen:=sizeof(addr);
  res:=Apus.Socket.recvfrom(sock,buf,size,PSockAddr(@addr),addrLen);
  if res>=0 then break;
  lastError:=WSAGetLastError;
  {$IFDEF MSWINDOWS}
  // WSAECONNRESET reports an ICMP "port unreachable" for an earlier datagram sent from this
  // socket, WSAEMSGSIZE - a dropped datagram longer than the buffer: neither is fatal
  if (lastError=WinSock2.WSAECONNRESET) or (lastError=WinSock2.WSAEMSGSIZE) then continue;
  {$ENDIF}
  exit(false);
 until false;
 lastError:=0;
 size:=res;
 ip:=addr.sin_addr.S_addr;
 port:=ntohs(addr.sin_port);
 result:=true;
end;

procedure TSocket.Close;
begin
 CloseSocket(sock);
 sock:=0;
end;

function TSocket.Listen: integer;
begin
 result:=Apus.Socket.listen(sock,SOMAXCONN);
end;

(*
function TSocket.LastError:integer;
begin
 {$IFDEF MSWINDOWS}
 result:=WSAGetLastError;
 {$ELSE}
 {$ENDIF}
end; *)

{$IFDEF MSWINDOWS}
var
   WSAdata:TWSAData;
{$ENDIF}

initialization
 {$IFDEF MSWINDOWS}
 WSAStartup($0202, WSAData);
 {$ENDIF}
finalization
 {$IFDEF MSWINDOWS}
 WSACleanup;
 {$ENDIF}
end.

