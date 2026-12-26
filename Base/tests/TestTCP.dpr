{$APPTYPE CONSOLE}
program TestTCP;
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils,
  Classes,
  Apus.Core,
  Apus.Types,
  Apus.Socket,
  Apus.TCP;

{$INCLUDE Test.inc}

const
  SERVER_PORT=35432;
  CLIENT_COUNT=3;
  MSG_PER_CLIENT=200;

type
  TTestServerUser=class(TTCPServerUser)
    procedure onDataReceived(var buf:TBuffer); override;
  end;

  TServerThread=class(TThread)
    ready:boolean;
    failed:boolean;
    errMsg:string;
    stopRequested:boolean;
    constructor Create;
    procedure Execute; override;
  end;

  TTestClient=class(TTCPClient)
    expectedClient:integer;
    receivedCount:integer;
    invalidPayload:boolean;
    procedure onDataReceived(var buf:TBuffer); override;
  end;

  TClientThread=class(TThread)
    idx:integer;
    passed:boolean;
    failMsg:string;
    constructor Create(clientIndex:integer);
    procedure Execute; override;
  end;

procedure TTestServerUser.onDataReceived(var buf:TBuffer);
var
  wb:TWriteBuffer;
  v:integer;
begin
  while buf.BytesLeft>=4 do begin
    v:=buf.ReadInt;
    wb.Init(4);
    wb.WriteInt(v);
    SendData(wb.AsBuffer);
  end;
end;

constructor TServerThread.Create;
begin
  inherited Create(false);
  FreeOnTerminate:=false;
end;

procedure TServerThread.Execute;
var
  server:TTCPServer;
begin
  try
    server:=TTCPServer.Create(SERVER_PORT,TTestServerUser);
    ready:=true;
    try
      while not stopRequested do begin
        server.Poll;
        Sleep(1);
      end;
    finally
      server.Free;
    end;
  except
    on e:Exception do begin
      failed:=true;
      errMsg:=e.ClassName+': '+ExceptionMsg(e);
      ready:=true;
    end;
  end;
end;

procedure TTestClient.onDataReceived(var buf:TBuffer);
var
  v,clientId,seq:integer;
begin
  while buf.BytesLeft>=4 do begin
    v:=buf.ReadInt;
    clientId:=(v shr 24) and $FF;
    seq:=v and $00FFFFFF;
    if clientId<>expectedClient then
      invalidPayload:=true;
    if (seq<1) or (seq>MSG_PER_CLIENT) then
      invalidPayload:=true;
    inc(receivedCount);
  end;
end;

constructor TClientThread.Create(clientIndex:integer);
begin
  inherited Create(false);
  FreeOnTerminate:=false;
  idx:=clientIndex;
end;

procedure TClientThread.Execute;
var
  client:TTestClient;
  wb:TWriteBuffer;
  i:integer;
  deadline:int64;
begin
  try
    client:=TTestClient.Create;
    try
      client.expectedClient:=idx;
      client.Connect('127.0.0.1:'+IntToStr(SERVER_PORT),2000);
      if not client.connected then begin
        failMsg:='connect failed';
        exit;
      end;

      for i:=1 to MSG_PER_CLIENT do begin
        wb.Init(4);
        wb.WriteInt((idx shl 24) or i);
        client.SendData(wb.AsBuffer);
      end;

      deadline:=CoreTime.Ticks+5000;
      while client.receivedCount<MSG_PER_CLIENT do begin
        client.Poll;
        if not client.connected then begin
          failMsg:='unexpected disconnect';
          exit;
        end;
        if CoreTime.Ticks>=deadline then begin
          failMsg:='timeout waiting echoes';
          exit;
        end;
        Sleep(1);
      end;

      if client.invalidPayload then begin
        failMsg:='invalid echoed payload';
        exit;
      end;
      passed:=true;
    finally
      client.Disconnect;
      client.Free;
    end;
  except
    on e:Exception do
      failMsg:='thread exception: '+e.ClassName+': '+ExceptionMsg(e);
  end;
end;

procedure TestMultiThreadEcho;
var
  server:TServerThread;
  clients:array[0..CLIENT_COUNT-1] of TClientThread;
  i:integer;
  waitDeadline:int64;
begin
  StartTest('TCP multi-thread echo');
  FillChar(clients,SizeOf(clients),0);
  server:=TServerThread.Create;
  try
    waitDeadline:=CoreTime.Ticks+3000;
    while (not server.ready) and (CoreTime.Ticks<waitDeadline) do
      Sleep(1);

    Check(server.ready,'server not ready');
    Check(not server.failed,'server start failed: '+server.errMsg);

    if server.ready and (not server.failed) then begin
      for i:=0 to High(clients) do
        clients[i]:=TClientThread.Create(i+1);
      for i:=0 to High(clients) do
        if clients[i]<>nil then
          clients[i].WaitFor;
      for i:=0 to High(clients) do
        if clients[i]<>nil then begin
          Check(clients[i].passed,'client '+IntToStr(i+1)+' failed: '+clients[i].failMsg);
          clients[i].Free;
          clients[i]:=nil;
        end;
    end;
  finally
    server.stopRequested:=true;
    server.WaitFor;
    Check(not server.failed,'server runtime error: '+server.errMsg);
    server.Free;
    for i:=0 to High(clients) do
      if clients[i]<>nil then
        clients[i].Free;
  end;
  EndTest;
end;

// Apus.Socket datagram I/O: TSocket.SendTo/ReceiveFrom over loopback
type
  TReconnectClient=class(TTCPClient)
    received,firstByte,closed:integer;
    reconnect:boolean;
    procedure onDataReceived(var buf:TBuffer); override;
    procedure onDisconnect; override;
  end;

procedure TReconnectClient.onDataReceived(var buf:TBuffer);
begin
  received:=buf.BytesLeft;
  firstByte:=buf.data[0]; // leave a partial message buffered
end;

procedure TReconnectClient.onDisconnect;
begin
  inc(closed);
  if reconnect then begin
    reconnect:=false;
    Connect('127.0.0.1:35444');
  end;
end;

procedure TestReconnect;
var
  listener,peer:TSocket;
  c:TReconnectClient;
  deadline:int64;
  i:integer;
  v:byte;
begin
  StartTest('Non-blocking accept and reconnect with unread bytes');
  listener:=TSocket.Create(TSocketProto.TCP);
  c:=TReconnectClient.Create;
  try
    Check(listener.Bind(35444) and (listener.Listen=0),'listen');
    Check(not listener.Accept(peer) and (listener.lastError=WSAEWOULDBLOCK),'no pending connection');
    c.Connect('127.0.0.1:35444');
    for i:=1 to 2 do begin
      deadline:=Time.Ticks+3000;
      while not listener.Accept(peer) do begin
        c.Poll;
        if Time.Ticks>=deadline then raise Exception.Create('accept timeout');
        Sleep(1);
      end;
      try
        Check(listener.lastError=0,'successful accept clears lastError');
        v:=i;
        Check(send(peer.sock,v,1,0)=1,'send');
        c.received:=0;
        repeat
          c.Poll;
          Sleep(1);
        until (c.received>0) or (Time.Ticks>=deadline);
        Check((c.received=1) and (c.firstByte=i),'only this session is visible');
      finally
        peer.Close;
      end;
      c.reconnect:=i=1;
      while (c.closed<i) and (Time.Ticks<deadline) do begin
        c.Poll;
        Sleep(1);
      end;
      Check((c.closed=i) and (c.disconnected=(i=2)),'callback owns the new connection state');
    end;
  finally
    c.Free;
    listener.Close;
  end;
  EndTest;
end;

procedure TestUdpDatagrams;
const
  PORT_A=35441;
  PORT_B=35442;
  PORT_CLOSED=35443; // nothing listens here
var
  a,b:TSocket;
  msg,buf:array[0..99] of byte;
  ip,loopback:cardinal;
  port:word;
  size,i:integer;
  ok:boolean;

  // wait for a datagram on a non-blocking socket
  function Receive(var s:TSocket):boolean;
  var
    deadline:int64;
  begin
    deadline:=Time.Ticks+2000;
    repeat
      size:=Length(buf);
      result:=s.ReceiveFrom(ip,port,buf,size);
      if result or (s.lastError<>WSAEWOULDBLOCK) then exit;
      Time.Sleep(2);
    until Time.Ticks>deadline;
  end;

begin
  StartTest('UDP datagrams');
  loopback:=htonl(LOCAL_IP);
  a:=TSocket.Create(TSocketProto.UDP);
  b:=TSocket.Create(TSocketProto.UDP);
  try
    Check(a.Bind(PORT_A) and b.Bind(PORT_B),'bind');
    Check(SetBroadcast(a.sock,true),'SO_BROADCAST');
    for i:=0 to High(msg) do msg[i]:=byte(i*7+1);

    size:=Length(buf);
    Check(not b.ReceiveFrom(ip,port,buf,size) and (b.lastError=WSAEWOULDBLOCK),'no datagram: WOULDBLOCK');

    Check(a.SendTo(loopback,PORT_B,msg,40),'SendTo');
    Check(Receive(b),'ReceiveFrom');
    Check((size=40) and CompareMem(@msg,@buf,40),'datagram content');
    Check((ip=loopback) and (port=PORT_A),'sender address');

    // datagram boundaries are kept
    Check(a.SendTo(loopback,PORT_B,msg,1) and a.SendTo(loopback,PORT_B,msg[1],77) and
      a.SendTo(loopback,PORT_B,msg[2],0),'SendTo x3');
    ok:=Receive(b) and (size=1) and (buf[0]=msg[0]);
    ok:=ok and Receive(b) and (size=77) and CompareMem(@msg[1],@buf,77);
    ok:=ok and Receive(b) and (size=0);
    Check(ok,'one ReceiveFrom per datagram, empty datagram included');

    // a datagram to a closed port must not break the sender: Windows reports the ICMP reply
    // as WSAECONNRESET on the next receive
    Check(a.SendTo(loopback,PORT_CLOSED,msg,10),'SendTo a closed port');
    Time.Sleep(50);
    size:=Length(buf);
    Check(not a.ReceiveFrom(ip,port,buf,size) and (a.lastError=WSAEWOULDBLOCK),
      'unreachable port is not a receive error');
    Check(b.SendTo(loopback,PORT_A,msg,20) and Receive(a) and (size=20) and (port=PORT_B),
      'socket works after an unreachable port');
  finally
    a.Close;
    b.Close;
  end;
  EndTest;
end;

begin
  writeln('=== TCP Tests ===');
  writeln;
  try
    TestMultiThreadEcho;
    TestReconnect;
    TestUdpDatagrams;

    writeln;
    if testsFailed=0 then
      writeln('All ',testsTotal,' tests passed!')
    else begin
      writeln(testsFailed,' of ',testsTotal,' tests FAILED');
      ExitCode:=1;
    end;
  except
    on e:Exception do begin
      writeln('Error: ',e.ClassName,': ',ExceptionMsg(e));
      ExitCode:=255;
    end;
  end;
  if IsDebuggerPresent then readln;
end.
