{$APPTYPE CONSOLE}
program TestHttpRequests;
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils, Apus.Core, Apus.Strings, Apus.Threads, Apus.EventMan,
  Apus.HttpServer, Apus.HttpRequests;

{$INCLUDE Test.inc}

const
  PORT=38181;
  URL='http://127.0.0.1:38181/';
  EVENT_NAME='Test\HttpResult';

type
  TRouter=class
    name:String8;
    parked:THttpReqHandle;
    procedure Request(ctx:THttpContext);
  end;

var
  server,otherServer:THttpServer;
  router:TRouter;
  signals,lastID:integer;
  syncDone,consumed:TLightweightEvent;
  chainedID:integer;
  syncOK:boolean;
  syncBody:String8;

procedure TRouter.Request(ctx:THttpContext);
begin
  if ctx.uri='headers' then
    ctx.Respond(name+'|'+ctx.Header('User-Agent')+'|'+ctx.Header('Accept')+'|'+
      ctx.Header('Accept-Encoding')+'|'+ctx.Header('X-Dont-Compress')+'|'+ctx.contentType,
      'text/plain','',csForce)
  else if ctx.uri='wait' then begin
    parked:=ctx.Handle;
    ctx.Defer(5000);
  end else if ctx.uri='missing' then
    ctx.RespondError('404 Not Found')
  else if ctx.method='POST' then
    ctx.Respond(ctx.body)
  else
    ctx.Respond(ctx.Param('text'));
end;

procedure Completed(event:TEventStr;tag:TTag);
begin
  inc(signals);
  lastID:=tag;
end;

procedure TestFields;
const
  sizes:array[0..6] of integer=(0,127,128,254,255,256,65537);
var
  names,values:Strings8;
  encoded,original:String8;
  i,n:integer;
begin
  StartTest('Text and binary form fields');
  SetLength(names,1);
  SetLength(values,1);
  names[0]:='a';
  original:='x\y'#13#10'z';
  values[0]:=original;
  encoded:=FormatPostBody(names,values,ctText);
  Check((encoded='x\\y\nz') and (values[0]=original),'text leaves the source intact');
  Check(FormatPostBody(names,values,ctText)=encoded,'text formatting is repeatable');
  for i:=0 to high(sizes) do begin
    n:=sizes[i];
    values[0]:=String8(StringOfChar('x',n));
    encoded:=FormatPostBody(names,values,ctBinary);
    if n<255 then
      Check((length(encoded)=n+1) and (byte(encoded[1])=n),'short length '+IntToStr(n))
    else
      Check((length(encoded)=n+4) and (byte(encoded[1])=255) and
        (byte(encoded[2])=byte(n)) and (byte(encoded[3])=byte(n shr 8)) and
        (byte(encoded[4])=byte(n shr 16)),'long length '+IntToStr(n));
  end;
  EndTest;
end;

procedure AwaitResult(id,expected:integer;const body:String8);
var
  deadline:int64;
  code,status,bytes:integer;
  response:String8;
begin
  deadline:=CoreTime.Ticks+4000;
  repeat
    server.Poll;
    if otherServer<>nil then otherServer.Poll;
    HandleSignals;
    Sleep(1);
  until (lastID=id) or (CoreTime.Ticks>=deadline);
  Check(lastID=id,'completion with the right ID');
  bytes:=GetRequestState(id);
  status:=GetRequestResult(id,response,@code);
  Check(code=expected,'HTTP status '+IntToStr(expected)+', got '+IntToStr(code));
  if expected=200 then begin
    Check(status=httpStatusCompleted,'completed');
    Check((response=body) and (bytes=length(body)),'response bytes for this request');
  end else
    Check((status=httpStatusFailed) and (response<>''),'error with response body');
  Check(GetRequestState(id)=-1,'consumed result');
end;

procedure TestOrigins;
const
  SECOND_URL='http://127.0.0.1:38182/headers';
  HEADERS='|ApusEngine/5|*/*|identity||';
var
  other:TRouter;
begin
  StartTest('Keep connections per origin and send consistent GET and POST headers');
  other:=TRouter.Create;
  try
    otherServer:=THttpServer.Create(38182);
    otherServer.onRequest:=other.Request;
    router.name:='first';
    other.name:='second';
    AwaitResult(HTTPRequest(URL+'headers','payload',EVENT_NAME,3000,ctBinary),
      200,'first'+HEADERS+'application/octet-stream');
    AwaitResult(HTTPRequest(SECOND_URL,'',EVENT_NAME),200,'second'+HEADERS);
    server.Poll;
    Check(server.ConnectionCount=1,'first connection stays open while using the second port');
    AwaitResult(HTTPRequest(URL+'headers','',EVENT_NAME),200,'first'+HEADERS);
    otherServer.Poll;
    Check(otherServer.ConnectionCount=1,'second connection stays open on return to the first port');
  finally
    FreeAndNil(otherServer);
    other.Free;
  end;
  EndTest;
end;

procedure TestRequests;
var
  body:String8;
begin
  StartTest('GET, POST, empty response and HTTP error');
  AwaitResult(HTTPRequest(URL+'get?text=abc','',EVENT_NAME),200,'abc');
  body:='abc'#0'yz';
  body[2]:=AnsiChar(255);
  body[6]:=AnsiChar(128);
  AwaitResult(HTTPRequest(URL+'echo',body,EVENT_NAME,3000,ctBinary),200,body);
  AwaitResult(HTTPRequest(URL+'empty','',EVENT_NAME),200,'');
  AwaitResult(HTTPRequest(URL+'missing','',EVENT_NAME),404,'');
  EndTest;
end;

procedure ConsumeAndRestart(event:TEventStr;tag:TTag);
var
  response:String8;
begin
  if (GetRequestResult(tag,response)=httpStatusCompleted) and (response='first') then
    chainedID:=HTTPRequest(URL+'get?text=second','',EVENT_NAME,3000);
  consumed.SetEvent;
end;

procedure TestReentrantResult;
var
  deadline:int64;
begin
  StartTest('Completion can consume the result and immediately start another request');
  consumed.Init;
  SetEventHandler('HTTPChain',ConsumeAndRestart,emInstant);
  try
    HTTPRequest(URL+'get?text=first','','HTTPChain',3000);
    deadline:=CoreTime.Ticks+4000;
    while not consumed.WaitFor(1) and (CoreTime.Ticks<deadline) do server.Poll;
    Check(consumed.WaitFor(0) and (chainedID<>0),'first callback ran');
    if chainedID<>0 then AwaitResult(chainedID,200,'second');
  finally
    RemoveEventHandler(ConsumeAndRestart);
  end;
  EndTest;
end;

procedure TestCancel;
var
  id,nextID,before,i:integer;
  deadline:int64;
begin
  StartTest('Cancelled POST cannot publish into a recycled slot');
  before:=signals;
  router.parked:=0;
  id:=HTTPRequest(URL+'wait','hold',EVENT_NAME,3000);
  deadline:=CoreTime.Ticks+3000;
  repeat
    server.Poll;
    Sleep(1);
  until (router.parked<>0) or (CoreTime.Ticks>=deadline);
  Check(router.parked<>0,'POST received by server');
  CancelRequest(id);
  Check(GetRequestState(id)=-1,'cancelled ID released');
  nextID:=HTTPRequest(URL+'get?text=new','',EVENT_NAME,3000);
  server.Respond(router.parked,'stale');
  AwaitResult(nextID,200,'new');
  DoneHTTPrequests;
  HandleSignals;
  Check(signals=before+1,'no stale completion');
  // More than the slot count, without consuming any cancelled result.
  for i:=1 to 24 do begin
    id:=HTTPRequest(URL+'empty','','',250);
    CancelRequest(id);
    server.Poll;
  end;
  AwaitResult(HTTPRequest(URL+'get?text=again','',EVENT_NAME),200,'again');
  EndTest;
end;

procedure SyncWorker;
begin
  try
    syncOK:=HTTPSyncRequestGet(URL+'get?text=sync',syncBody);
  finally
    syncDone.SetEvent;
  end;
end;

procedure TestSync;
var
  worker:IThread;
  deadline:int64;
  s:String8;
begin
  StartTest('Synchronous timeout and default wait');
  syncDone.Init;
  worker:=Thread.Start('SyncGet',TThreadProc(@SyncWorker));
  Check(not syncDone.WaitFor(50),'waits for the server by default');
  deadline:=CoreTime.Ticks+4000;
  while not syncDone.WaitFor(1) and (CoreTime.Ticks<deadline) do server.Poll;
  worker.Wait(1000);
  Check(syncDone.WaitFor(0) and syncOK and (syncBody='sync'),'successful synchronous GET');
  // The server is not polled until after the explicit deadline.
  Check(not HTTPSyncRequestGet(URL+'empty',s,50),'timeout');
  server.Poll;
  EndTest;
end;

begin
  try
    TestFields;
    router:=TRouter.Create;
    server:=THttpServer.Create(PORT);
    server.onRequest:=router.Request;
    SetEventHandler(EVENT_NAME,Completed,emQueued);
    try
      TestOrigins;
      TestRequests;
      TestReentrantResult;
      TestCancel;
      TestSync;
    finally
      server.Free;
      DoneHTTPrequests;
      RemoveEventHandler(Completed);
      router.Free;
    end;
    if testsFailed=0 then writeln('All ',testsTotal,' tests passed!')
    else ExitCode:=1;
  except
    on e:Exception do begin
      writeln('Error: ',e.ClassName,': ',ExceptionMsg(e));
      ExitCode:=1;
    end;
  end;
  if IsDebuggerPresent then readln;
end.
