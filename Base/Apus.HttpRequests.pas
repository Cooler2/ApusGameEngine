// Cross-platform support for HTTP GET and POST async requests
//
// Copyright (C) 2013 Apus Software
// Author: Ivan Polyacov (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)

{$IFDEF IOS}{$S-} {$modeswitch objectivec1}{$ENDIF}
{$I defines.inc}
unit Apus.HttpRequests;
interface
 uses Apus.Core;

 const
  httpStatusFree = 0; // element not used
  httpStatusPending = 1; // Initiated, but not sent yet
  httpStatusSent = 2; // waiting for response
  httpStatusFailed = 10;  // request completed with error
  httpStatusCompleted = 11; // request completed successfully

 type
  TContentType=(ctMultipart,ctUrlencoded,ctBinary,ctText,ctAuto);

 var
  httpUseCookies:boolean=false; // send/store cookies
  // Statistics
  avgResponseTime,maxResponseTime:integer; // average and maximum execution time of requests in ms (of successful ones, if a timeout is set)
  requestsFailed,requestsSucceed,requestsTime,requestsTimeCount:integer;

 // Perform HTTP GET request and wait for data
 // True for a successful 2xx response. Zero means no extra caller deadline.
 function HTTPSyncRequestGet(url:string;var response:String8;timeout:integer=0):boolean;

 // Start HTTP request to URL, if postdata='' then request is GET, otherwise - POST
 // Upon completion (or in case of failure), "event" will be signaled with tag=requestID
 // Return value: request ID
 function HTTPRequest(url:string8;postdata:string8='';event:string8='';timeout:integer=0;
   contentType:TContentType=ctText):integer;

 // Discard the result and release the ID immediately. A previously queued event can still arrive.
 procedure CancelRequest(reqID:integer);

 // Returns httpStatusPending, httpStatusSent, httpStatusCompleted or httpStatusFailed.
 // The last two consume the ID. httpStatus receives the HTTP code (0 if unavailable).
 function GetRequestResult(ID:integer;out response:String8;httpStatus:PInteger=nil):integer;
 // If the request status is Sent or Completed, return the number of bytes downloaded
 function GetRequestState(ID:integer):integer;
 // Return the error code of a request that failed
 function GetRequestError(ID:integer):integer;

 // Format POST body with specified parameters using specified content type
 function FormatPostBody(paramNames,paramValues:Strings8;contentType:TContentType=ctAuto):String8;

 // Optional, process-wide. Done waits for workers and closes pooled transports.
 procedure InitHTTPrequests;
 procedure DoneHTTPrequests;

implementation
uses SysUtils, Classes, Apus.EventMan, Apus.Log,
  {$IFDEF IOS}iPhoneAll,{$ELSE}
  {$IFDEF FPC}fphttpclient,{$ELSE}WinInet, Windows,{$ENDIF}
  {$ENDIF}
  Apus.Strings, Apus.Conv, Apus.Threads;

type
  THTTPWorker=class;
  TRequest=record
    ID,status,receivedBytes,errorCode,httpStatus:integer;
    response:String8;
    worker:THTTPWorker;
    {$IFDEF IOS}
    url,postdata,event:String8;
    timeSent:int64;
    con:id;
    {$ENDIF}
  end;

  // Workers own their inputs and transport. Only the matching worker can publish
  // a result. Cancellation immediately detaches the slot, even during blocking I/O.
  THTTPWorker=class
    slot,id,timeout:integer;
    url,postdata,event:String8;
    contentType:TContentType;
    threadRef:IThread;
    httpStatus,errorCode:integer;
    response:String8;
    {$IFNDEF IOS}
    procedure Execute;
    procedure Transfer;
    function Progress(bytes:integer):boolean;
    function ContentHeader:String8;
    {$IFDEF FPC}
    procedure Received(sender:TObject;const total,current:int64);
    {$ENDIF}
    {$ENDIF}
  end;

var
  requests:array[1..20] of TRequest;
  lastID:integer;
  critSect:TLock;
  closing:boolean;
  workers:TList; // includes detached workers until they finish dispatching events
  {$IFDEF DELPHI}
  hMain:HInternet;
  {$ENDIF}

{$IF DEFINED(FPC) AND NOT DEFINED(IOS)}
type
  // FPC 3.2.2 tests the request headers for Connection: close and can
  // reuse the current socket for a different URL. Keep connections origin-local.
  TPooledClient=class(TFPHTTPClient)
  protected
    origin:string;
    function HasConnectionClose:boolean; override;
    procedure DoMethod(const method,url:string;stream:TStream;const codes:array of integer); override;
  end;

var
  // Least recently returned first. Only idle clients are in this array.
  idleClients:array[1..20] of TPooledClient;
  idleCount:integer;
{$IFEND}

  {$IFDEF IOS}
   type
    TConnectionDelegate=objcclass(NSObject,NSURLConnectionDelegateProtocol)
     procedure connection_didReceiveResponse(connection: NSURLConnection; response: NSURLResponse); message 'connection:didReceiveResponse:';
     procedure connection_didFailWithError(connection: NSURLConnection; error: NSError); message 'connection:didFailWithError:';
     procedure connection_didReceiveData(connection: NSURLConnection; data: NSData); message 'connection:didReceiveData:';
     procedure connectionDidFinishLoading(connection: NSURLConnection); message 'connectionDidFinishLoading:';
    end;
   var
    delegate:TConnectionDelegate;

   function GetConnectionURL(con:NSUrlConnection):string;
    begin
     result:='unknown';
    end;

   function FindRequest(con:NSURLConnection):integer;
    var
     i:integer;
    begin
     result:=0;
     for i:=1 to high(requests) do
      if requests[i].con=con then begin
       result:=i; exit;
      end;
     raise EWarning.Create('HTTP request not found for '+GetConnectionURL(con));
    end;

   procedure TConnectionDelegate.connection_didReceiveResponse(connection: NSURLConnection; response: NSURLResponse);
    begin
    end;

   procedure TConnectionDelegate.connection_didReceiveData(connection: NSURLConnection; data: NSData);
    var
     r:integer;
     st:string;
    begin
     r:=FindRequest(connection);
     SetLength(st,data.length);
     data.getBytes_length(@st[1],data.length);
     requests[r].response:=requests[r].response+st;
    end;

   procedure tConnectionDelegate.connectionDidFinishLoading(connection: NSURLConnection);
    var
      r:integer;
    begin
     r:=FindRequest(connection);
     if requests[r].status<10 then begin
      requests[r].status:=httpStatusCompleted;
      Log.Debug('HTTP request '+Conv.ToStr(requests[r].id)+' completed: '+requests[r].url);
      Signal(requests[r].event,requests[r].id);
     end;
    end;

   procedure TConnectionDelegate.connection_didFailWithError(connection: NSURLConnection; error: NSError);
    var
     req:integer;
     url:string;
    begin
     req:=FindRequest(connection);
     requests[req].status:=httpStatusFailed;
     Log.Force('HTTP request '+Conv.ToStr(requests[req].id)+' failed: '+requests[req].url+' ERROR: '+error.localizedDescription.UTF8String);
     Signal(requests[req].event,requests[req].id);
    end;

   procedure InternalInit;
    begin
     if delegate=nil then delegate:=TConnectionDelegate.alloc.init;
    end;

   procedure InternalCleanup;
    begin
     if delegate<>nil then delegate.release;
     delegate:=nil;
    end;

   procedure SendRequest(var r:TRequest);
    var
     st:string;
     url:NSURL;
     request:NSMutableURLRequest;
     connection:NSURLConnection;
    begin
     InternalInit;
     st:=r.url;
     url:=NSURL.UrlWithString(NSSTR(PChar(st)));
     request:=NSURLRequest.requestWithURL_cachePolicy_timeoutInterval(url,
       NSURLRequestReloadIgnoringLocalAndRemoteCacheData,3);
     if r.postdata<>'' then begin
      request.setHTTPMethod(NSSTR('POST'));
      request.setHTTPBody(NSData.DataWithBytes_length(@r.postdata[1],length(r.postdata)));
      Log.Debug(Conv.ToStr(r.id)+' POST '+st+' size: '+Conv.ToStr(length(r.postdata)));
     end else
      Log.Debug(Conv.ToStr(r.id)+' GET '+st);
     connection:=NSURLConnection.connectionWithRequest_delegate(request,delegate);
     r.status:=httpStatusSent;
     r.timeSent:=CoreTime.Ticks;
     r.con:=connection;
     connection.retain;
    end;
 {$ENDIF}  // IOS

{$IFNDEF IOS}
const
  HTTP_AGENT='ApusEngine/5';
  HTTP_ACCEPT='*/*';
  HTTP_ENCODING='identity'; // Both transports must return the same uncompressed body.

function THTTPWorker.ContentHeader:String8;
var
  n:integer;
begin
  result:='';
  case contentType of
    ctUrlencoded:result:='application/x-www-form-urlencoded';
    ctBinary:result:='application/octet-stream';
    ctText:result:='text/plain';
    ctMultipart,ctAuto:begin
      n:=pos(#13#10,postdata);
      if (n>3) and (copy(postdata,1,2)='--') then
        result:='multipart/form-data; boundary='+copy(postdata,3,n-3)
      else if contentType=ctAuto then result:='application/x-www-form-urlencoded';
    end;
  end;
end;

function THTTPWorker.Progress(bytes:integer):boolean;
begin
  critSect.Enter;
  try
    result:=requests[slot].worker=self;
    if result then begin
      requests[slot].status:=httpStatusSent;
      requests[slot].receivedBytes:=bytes;
    end;
  finally
    critSect.Leave;
  end;
end;

{$IFDEF FPC}
function TPooledClient.HasConnectionClose:boolean;
begin
  result:=inherited HasConnectionClose or IsRedirect(ResponseStatusCode) or
    SameText(GetHeader(ResponseHeaders,'Connection'),'close');
end;

function RequestOrigin(const url:string):string;
var
  n:integer;
begin
  n:=pos('://',url)+3;
  while (n<=length(url)) and not (url[n] in ['/','?','#']) do inc(n);
  result:=copy(url,1,n-1);
end;

function TakeClient(const target:string):TPooledClient;
var
  i,j:integer;
begin
  result:=nil;
  critSect.Enter;
  try
    // Prefer a warm connection. Repurpose the oldest only when the pool is full.
    for i:=idleCount downto 1 do
      if (idleClients[i].origin=target) or ((i=1) and (idleCount=high(idleClients))) then begin
        result:=idleClients[i];
        for j:=i to idleCount-1 do idleClients[j]:=idleClients[j+1];
        idleClients[idleCount]:=nil;
        dec(idleCount);
        break;
      end;
  finally
    critSect.Leave;
  end;
  if result=nil then result:=TPooledClient.Create(nil);
end;

procedure TPooledClient.DoMethod(const method,url:string;stream:TStream;const codes:array of integer);
var
  target:string;
begin
  // Redirects can change the origin after checkout.
  target:=RequestOrigin(url);
  if origin<>target then begin
    DisconnectFromServer;
    Cookies.Clear;
    origin:=target;
  end;
  if not httpUseCookies then Cookies.Clear;
  inherited DoMethod(method,url,stream,codes);
end;

procedure THTTPWorker.Received(sender:TObject;const total,current:int64);
begin
  if not Progress(current) then TFPHTTPClient(sender).Terminate;
end;

procedure THTTPWorker.Transfer;
var
  client:TPooledClient;
  data:TMemoryStream;
  body:TStringStream;
  header:String8;
begin
  client:=TakeClient(RequestOrigin(url));
  body:=nil;
  data:=nil;
  try
    client.AllowRedirect:=true;
    client.KeepConnection:=true;
    client.IOTimeout:=30000;
    client.ConnectTimeout:=4000;
    if timeout>0 then begin
      client.IOTimeout:=timeout;
      client.ConnectTimeout:=timeout;
    end;
    client.OnDataReceived:=Received;
    client.RequestHeaders.Clear;
    client.AddHeader('User-Agent',HTTP_AGENT);
    client.AddHeader('Accept',HTTP_ACCEPT);
    client.AddHeader('Accept-Encoding',HTTP_ENCODING);
    data:=TMemoryStream.Create;
    if postdata='' then
      client.HTTPMethod('GET',url,data,[])
    else begin
      header:=ContentHeader;
      if header<>'' then client.AddHeader('Content-Type',header);
      body:=TStringStream.Create(postdata);
      client.RequestBody:=body;
      client.HTTPMethod('POST',url,data,[]);
    end;
    if client.Terminated then exit;
    httpStatus:=client.ResponseStatusCode;
    SetLength(response,data.Size);
    if data.Size>0 then move(data.Memory^,response[1],data.Size);
    client.RequestBody:=nil;
    client.OnDataReceived:=nil;
    // Only return a client after the entire response has been read.
    critSect.Enter;
    try
      if idleCount<high(idleClients) then begin
        inc(idleCount);
        idleClients[idleCount]:=client;
        client:=nil;
      end;
    finally
      critSect.Leave;
    end;
  finally
    client.Free;
    body.Free;
    data.Free;
  end;
end;
{$ELSE}
procedure THTTPWorker.Transfer;
var
  parts:TURLComponentsA;
  connection,handle:HInternet;
  host,path,verb,headers,header:String8;
  flags,size,index,code,bytes:cardinal;
  downloaded:integer;
  buf:array[0..16383] of byte;
  data:TMemoryStream;
  body:pointer;
begin
  // WinInet pools the underlying connections. Each operation owns its handles.
  parts:=Default(TURLComponentsA);
  parts.dwStructSize:=SizeOf(parts);
  parts.dwHostNameLength:=1;
  parts.dwUrlPathLength:=1;
  if not InternetCrackUrlA(PAnsiChar(url),length(url),0,parts) then RaiseLastOSError;
  SetString(host,parts.lpszHostName,parts.dwHostNameLength);
  SetString(path,parts.lpszUrlPath,parts.dwUrlPathLength);
  if path='' then path:='/';
  connection:=InternetConnectA(hMain,PAnsiChar(host),parts.nPort,nil,nil,INTERNET_SERVICE_HTTP,0,0);
  if connection=nil then RaiseLastOSError;
  try
    flags:=INTERNET_FLAG_KEEP_CONNECTION or INTERNET_FLAG_RELOAD or INTERNET_FLAG_NO_CACHE_WRITE;
    if not httpUseCookies then flags:=flags or INTERNET_FLAG_NO_COOKIES;
    if parts.nScheme=INTERNET_SCHEME_HTTPS then flags:=flags or INTERNET_FLAG_SECURE;
    verb:='GET';
    headers:='Accept: '+HTTP_ACCEPT+#13#10+'Accept-Encoding: '+HTTP_ENCODING+#13#10;
    body:=nil;
    if postdata<>'' then begin
      verb:='POST';
      body:=pointer(postdata);
      header:=ContentHeader;
      if header<>'' then headers:=headers+'Content-Type: '+header+#13#10;
    end;
    handle:=HttpOpenRequestA(connection,PAnsiChar(verb),PAnsiChar(path),nil,nil,nil,flags,0);
    if handle=nil then RaiseLastOSError;
    try
      if timeout>0 then begin
        InternetSetOptionA(handle,INTERNET_OPTION_CONNECT_TIMEOUT,@timeout,4);
        InternetSetOptionA(handle,INTERNET_OPTION_RECEIVE_TIMEOUT,@timeout,4);
        InternetSetOptionA(handle,INTERNET_OPTION_SEND_TIMEOUT,@timeout,4);
      end;
      if not HttpSendRequestA(handle,PAnsiChar(headers),length(headers),body,length(postdata)) then
        RaiseLastOSError;
      size:=SizeOf(code);
      index:=0;
      if not HttpQueryInfoA(handle,HTTP_QUERY_STATUS_CODE or HTTP_QUERY_FLAG_NUMBER,@code,size,index) then
        RaiseLastOSError;
      httpStatus:=code;
      data:=TMemoryStream.Create;
      try
        downloaded:=0;
        repeat
          if not InternetReadFile(handle,@buf,SizeOf(buf),bytes) then RaiseLastOSError;
          if bytes=0 then break;
          data.WriteBuffer(buf,bytes);
          inc(downloaded,bytes);
          if not Progress(downloaded) then exit;
        until false;
        SetLength(response,downloaded);
        if downloaded>0 then move(data.Memory^,response[1],downloaded);
      finally
        data.Free;
      end;
    finally
      InternetCloseHandle(handle);
    end;
  finally
    InternetCloseHandle(connection);
  end;
end;
{$ENDIF}

procedure THTTPWorker.Execute;
var
  start,elapsed:int64;
  success:boolean;
begin
  try
    if not Progress(0) then exit;
    start:=CoreTime.Ticks;
    success:=false;
    try
      Transfer;
      success:=httpStatus div 100=2;
    except
      on e:Exception do begin
        if e is EOSError then errorCode:=EOSError(e).ErrorCode
          else errorCode:=-1;
        response:=String8(ExceptionMsg(e));
      end;
    end;
    elapsed:=CoreTime.Ticks-start;
    critSect.Enter;
    try
      if requests[slot].worker<>self then exit;
      requests[slot].worker:=nil;
      requests[slot].response:=response;
      requests[slot].receivedBytes:=length(response);
      requests[slot].httpStatus:=httpStatus;
      requests[slot].errorCode:=errorCode;
      if success then begin
        requests[slot].status:=httpStatusCompleted;
        inc(requestsSucceed);
        if timeout>0 then begin
          if elapsed>maxResponseTime then maxResponseTime:=elapsed;
          inc(requestsTime,elapsed);
          inc(requestsTimeCount);
          avgResponseTime:=round(requestsTime/requestsTimeCount);
        end;
      end else begin
        requests[slot].status:=httpStatusFailed;
        inc(requestsFailed);
      end;
    finally
      critSect.Leave;
    end;
    // A handler may consume the result and reuse the slot inside Signal.
    if event<>'' then Signal(event,id);
  finally
    critSect.Enter;
    try
      workers.Remove(self);
    finally
      critSect.Leave;
    end;
    Free;
  end;
end;
{$ENDIF}

procedure InitHTTPrequests;
{$IFDEF DELPHI}
var
  ms:cardinal;
{$ENDIF}
begin
  critSect.Enter;
  try
    if closing then raise EWarning.Create('HTTP is shutting down');
    {$IFDEF IOS}
    InternalInit;
    {$ELSE}
    {$IFDEF DELPHI}
    if hMain<>nil then exit;
    hMain:=InternetOpen(HTTP_AGENT,INTERNET_OPEN_TYPE_PRECONFIG,nil,nil,0);
    if hMain=nil then RaiseLastOSError;
    ms:=4000;
    InternetSetOptionA(hMain,INTERNET_OPTION_CONNECT_TIMEOUT,@ms,4);
    ms:=30000;
    InternetSetOptionA(hMain,INTERNET_OPTION_RECEIVE_TIMEOUT,@ms,4);
    InternetSetOptionA(hMain,INTERNET_OPTION_SEND_TIMEOUT,@ms,4);
    {$ENDIF}
    {$ENDIF}
  finally
    critSect.Leave;
  end;
end;

function HTTPRequest(url:String8;postdata:String8;event:String8;timeout:integer;
  contentType:TContentType):integer;
var
  i:integer;
  worker:THTTPWorker;
begin
  if pos('http',url)<>1 then url:='http://'+url;
  critSect.Enter;
  try
    InitHTTPrequests;
    for i:=1 to high(requests) do
      if requests[i].status=httpStatusFree then begin
        inc(lastID);
        result:=lastID;
        requests[i].ID:=result;
        requests[i].status:=httpStatusPending;
        worker:=nil;
        try
          {$IFDEF IOS}
          requests[i].url:=url;
          requests[i].postdata:=postdata;
          requests[i].event:=event;
          SendRequest(requests[i]);
          {$ELSE}
          worker:=THTTPWorker.Create;
          worker.slot:=i;
          worker.id:=result;
          worker.url:=url;
          worker.postdata:=postdata;
          worker.event:=event;
          worker.timeout:=timeout;
          worker.contentType:=contentType;
          requests[i].worker:=worker;
          workers.Add(worker);
          worker.threadRef:=Thread.Start('HTTP-'+Conv.ToStr(result),worker.Execute);
          {$ENDIF}
        except
          requests[i]:=Default(TRequest);
          workers.Remove(worker);
          worker.Free;
          raise;
        end;
        exit;
      end;
    raise EWarning.Create('HTTP: too many HTTP requests');
  finally
    critSect.Leave;
  end;
end;

procedure CancelRequest(reqID:integer);
var
  i:integer;
begin
  critSect.Enter;
  try
    for i:=1 to high(requests) do
      if (requests[i].ID=reqID) and (requests[i].status<>httpStatusFree) then begin
        {$IFDEF IOS}
        requests[i].con.cancel;
        requests[i].con.release;
        {$ENDIF}
        requests[i]:=Default(TRequest);
        exit;
      end;
  finally
    critSect.Leave;
  end;
end;

function GetRequestResult(ID:integer;out response:String8;httpStatus:PInteger):integer;
var
  i:integer;
begin
  response:='';
  if httpStatus<>nil then httpStatus^:=0;
  critSect.Enter;
  try
    for i:=1 to high(requests) do
      if (requests[i].status<>httpStatusFree) and (requests[i].ID=ID) then begin
        result:=requests[i].status;
        if result>=httpStatusFailed then begin
          response:=requests[i].response;
          if httpStatus<>nil then httpStatus^:=requests[i].httpStatus;
          {$IFDEF IOS}
          requests[i].con.release;
          {$ENDIF}
          requests[i]:=Default(TRequest);
        end;
        exit;
      end;
    raise EWarning.Create('HTTP: request not found, ID='+Conv.ToStr(id));
  finally
    critSect.Leave;
  end;
end;

function GetRequestState(ID:integer):integer;
var
  i:integer;
begin
  critSect.Enter;
  try
    for i:=1 to high(requests) do
      if (requests[i].status in [httpStatusSent,httpStatusCompleted]) and
        (requests[i].ID=ID) then exit(requests[i].receivedBytes);
    result:=-1;
  finally
    critSect.Leave;
  end;
end;

function GetRequestError(ID:integer):integer;
var
  i:integer;
begin
  critSect.Enter;
  try
    for i:=1 to high(requests) do
      if requests[i].ID=ID then exit(requests[i].errorCode);
    result:=0;
  finally
    critSect.Leave;
  end;
end;

function HTTPSyncRequestGet(url:string;var response:String8;timeout:integer):boolean;
var
  req,res:integer;
  deadline:int64;
begin
  response:='';
  result:=false;
  deadline:=CoreTime.Ticks+timeout;
  try
    req:=HTTPRequest(String8(url),'','',timeout);
    repeat
      res:=GetRequestResult(req,response);
      if res>=httpStatusFailed then exit(res=httpStatusCompleted);
      if (timeout>0) and (CoreTime.Ticks>=deadline) then begin
        CancelRequest(req);
        exit;
      end;
      Sleep(1);
    until false;
  except
    on e:Exception do Log.Warn('Failed to request URL '+url+': '+ExceptionMsg(e));
  end;
end;

procedure DoneHTTPrequests;
var
  active:array of IThread;
  i:integer;
begin
  critSect.Enter;
  try
    if closing then exit;
    closing:=true;
    SetLength(active,workers.Count);
    for i:=0 to high(active) do active[i]:=THTTPWorker(workers[i]).threadRef;
  finally
    critSect.Leave;
  end;
  // Workers need the lock to publish their results and leave the active list.
  for i:=0 to high(active) do
    if not active[i].IsCurrent then active[i].Wait;
  critSect.Enter;
  try
    {$IFDEF IOS}
    InternalCleanup;
    {$ELSE}
    {$IFDEF FPC}
    for i:=1 to idleCount do FreeAndNil(idleClients[i]);
    idleCount:=0;
    {$ELSE}
    if hMain<>nil then InternetCloseHandle(hMain);
    hMain:=nil;
    {$ENDIF}
    {$ENDIF}
    closing:=false;
  finally
    critSect.Leave;
  end;
end;

 function FormatPostBody(paramNames,paramValues:Strings8;contentType:TContentType):String8;
  var
   i,j,c,s:integer;
   boundary:string;
   b:byte;
   part:String8;
  begin
   if length(paramNames)<>length(paramValues) then raise EError.Create('FPB error');
   if contentType=ctAuto then begin
    c:=0; s:=0;
    for i:=0 to length(paramValues)-1 do begin
     inc(s,length(paramNames[i]));
     inc(c,length(paramNames[i]));
     inc(s,length(paramValues[i]));
     for j:=1 to length(paramValues[i]) do begin
      b:=byte(paramValues[i][j]);
      if (b<48) or (b>127) then inc(c,3)
       else inc(c);
     end;
    end;
    if c<s+50*length(paramValues) then contentType:=ctUrlencoded
     else contentType:=ctMultipart;
   end;
   result:='';
   case contentType of
    ctMultipart:begin
      // multipart/formdata
      boundary:='--'+IntToHex(CoreTime.Ticks+random(10000000),8);
      result:=boundary;
      for i:=0 to length(paramNames)-1 do begin
       result:=result+#13#10'Content-Disposition: form-data; name="'+paramNames[i]+'"'+#13#10+
          'Content-type: application/octet-stream'#13#10#13#10+
          paramValues[i]+#13#10+boundary;
      end;
      result:=result+'--'#13#10;
    end;
    ctUrlencoded:begin
      // x-www-urlencode
      for i:=0 to high(paramNames) do begin
       if i>0 then result:=result+'&';
       if (paramNames[i]='') or (paramValues[i]='') then
        result:=result+(paramNames[i]+paramValues[i]).UrlEncode
       else
        result:=result+paramNames[i].UrlEncode+'='+paramValues[i].UrlEncode;
      end;
    end;
    ctText:begin
     // text/plain - paramValues only
     for i:=0 to high(paramValues) do begin
      if i>0 then result:=result+#13#10;
      part:=paramValues[i].ReplaceAll('\','\\');
      result:=result+part.ReplaceAll(#13#10,'\n');
     end;
    end;
    ctBinary:begin
     // application/octet-stream - paramValues only!
     for i:=0 to high(paramValues) do begin
      s:=length(paramValues[i]);
      // Write the length as bytes. A Delphi Char would be encoded as UTF-8.
      if s>$FFFFFF then raise EError.Create('HTTP binary field exceeds 24-bit length');
      j:=length(result)+1;
      if s>=255 then begin
        SetLength(result,j+3+s);
        result[j]:=AnsiChar(255);
        result[j+1]:=AnsiChar(byte(s));
        result[j+2]:=AnsiChar(byte(s shr 8));
        result[j+3]:=AnsiChar(byte(s shr 16));
        inc(j,4);
      end else begin
        SetLength(result,j+s);
        result[j]:=AnsiChar(s);
        inc(j);
      end;
      if s>0 then move(paramValues[i][1],result[j],s);
     end;
    end;
   end;
  end;

initialization
  critSect.Init('HTTPrequest',60);
  workers:=TList.Create;
finalization
  DoneHTTPrequests;
  workers.Free;
  critSect.Cleanup;
end.
