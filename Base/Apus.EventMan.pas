// Event manager
//
// Copyright (C) 2004 Apus Software
// Author: Ivan Polyacov (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
//
// Main hierarchy categories:
//  debug\ - debug events
//  kbd\ - keyboard events (KeyDown, KeyUp)
//  mouse\ - mouse events (Move, Delta, BtnDown, BtnUp)
//  net\ - network data send/receive events
//  error\ - errors
//  engine\ - engine events
//  UI\ - user interface events
{$I defines.inc}
unit Apus.EventMan;
interface
uses Apus.Core;
type
 // Processing mode (bound by the event handler)
 TEventMode=(emQueued,   // events are put into the thread queue
             emInstant,  // the handler is called immediately in the context of the thread where the event occurred
             emMixed);   // direct same-thread signals run immediately, others are queued

 // String that identifies an event
 // Format: category\subcategory\..\sub..subcategory\name
// EventStr=string[127];
 TEventStr=String8;
 TTag=NativeInt;

 // Handlers receive the original event name, including when registered on a parent.
 TEventHandler=procedure(event:TEventStr;tag:TTag);

 // Set event handling procedure
 // event may contain multiple values (comma-separated)
 procedure SetEventHandler(event:TEventStr;handler:TEventHandler;mode:TEventMode=emInstant);
 // Remove a handler for one name (case-insensitive) or all names. Pending calls remain queued.
 procedure RemoveEventHandler(handler:TEventHandler;event:TEventStr='');

 // Each registration chooses its own delivery mode.
 procedure Signal(event:TEventStr;tag:TTag=0);
 // Delay in ms applies to emQueued and emMixed, even on the registering thread.
 // emInstant handlers still run inside this call on the sending thread.
 procedure DelayedSignal(event:TEventStr;delay:integer;tag:TTag=0);

 // Process signals synchronously (a thread that registers synchronous handlers must call this regularly)
 procedure HandleSignals;

 // Link an event to another event (the tag may be new; if it is -1, the old one is kept)
 // If redirect=true and a link exists, handling of the signal at more general levels is cancelled
 procedure Link(event,newEvent:TEventStr;tag:TTag=-1;redirect:boolean=false);
 // Remove a link between events
 procedure Unlink(event,linkedEvent:TEventStr);
 // Remove outgoing links from this name and its descendants. Omit the name to clear all links.
 procedure UnlinkAll(event:TEventStr='');

 //procedure LinkProc(event:TEventStr;handler:TProcedure); // TODO: fix string type mismatch

 // Check if event has form of XXX\YYY where XXX is eventClass (case-insensitive). Returns YYY part in subEvent
 function EventOfClass(event,eventClass:TEventStr;var subEvent:TEventStr):boolean; overload;
 function EventOfClass(var event:TeventStr;eventClass:TEventStr):boolean; inline; overload;

 function PackTag(byte0,byte1:byte;byte2:byte=0;byte3:byte=0):TTag; overload;
 function PackTag(loWord,hiWord:word):TTag; overload;
 function ByteFromTag(tag:TTag;byteIdx:integer):byte;
 function WordFromTag(tag:TTag;wordIdx:integer):word;


implementation
 uses SysUtils, Apus.Conv, Apus.Log, Apus.Threads, Apus.Strings;

function GetThreadName:String8;
 begin
  result:=Thread.GetName;
 end;

function ExMsg(const e:Exception):String8;
 begin
  result:=ExceptionMsg(e);
 end;
const
 queueMask = 1023;
type
 PHandler=^THandler;
 THandler=record
  event:TEventStr;
  handler:TEventHandler;
  threadNum:integer; // index in the thread array (-1 - asynchronous handling)
  mode:TEventMode;
  setFrom:pointer;
  next:PHandler;
 end;

 PLink=^TLink;
 TLink=record
  event:TEventStr;
  LinkedEvent:TEventStr;
  tag:TTag;
  next:PLink;
  redirect,keepOriginalTag:boolean;
 end;

 // Event queue item
 TQueuedEvent=record
  event:TEventStr; // event
  handler:TEventHandler; // who should handle it
  tag:TTag;
  callerThread:TThreadIdent; // thread it was sent from
  callerIP:UIntPtr; // Signal call site
  time:int64; // when the event should be handled (only for delayed signals)
 end;

 // Event queue for each thread that has any signal handlers
 TThreadQueue=record
  threadID:TThreadIdent;
  queue:array[0..queueMask] of TQueuedEvent;
  delayed:array of TQueuedEvent; // allocated on first use, reused between bursts
  first,last,delcnt:integer;
  procedure LogQueueDump; // writes the state of the whole queue to the log
 end;

var
 // Event handlers
 handlers:array[0..255] of PHandler;

 threads:array of TThreadQueue;
 threadCnt:integer=0;

 // Event stack (max depth - 8 events)
 StackSize:integer=0;
// EventStack:array[1..8] of EventStr;
// stacklog:string;

 links:array[0..255] of PLink;

 critSect:TLock;
 finalized:boolean; // set in finalization: threads that outlive this unit must not touch its state

function PackTag(byte0,byte1:byte;byte2:byte=0;byte3:byte=0):TTag; overload;
 begin
  result:=TTag(byte0+byte1 shl 8+byte2 shl 16+byte3 shl 24);
 end;

function PackTag(loWord,hiWord:word):TTag; overload;
 begin
  result:=TTag(loWord+hiWord shl 16);
 end;

function ByteFromTag(tag:TTag;byteIdx:integer):byte;
 begin
  result:=byte(tag shr (byteIdx*8));
 end;

function WordFromTag(tag:TTag;wordIdx:integer):word;
 begin
  result:=word(tag shr (wordIdx*16));
 end;

function EventOfClass(var event:TeventStr;eventClass:TEventStr):boolean; inline; overload;
 begin
  result:=EventOfClass(event,eventClass,event);
 end;

function EventOfClass(event,eventClass:TEventStr;var subEvent:TEventStr):boolean;
 var
  i,l:integer;
 begin
  i:=length(eventClass);
  l:=length(event);
  if l<=i then begin
   if (l=i) and event.Same(eventClass) then begin
    subEvent:=''; exit(true);
   end;
   exit(false);
  end;
  if event[i+1]<>'\' then exit(false);
  if not event.Left(i).Same(eventClass) then exit(false);
  subEvent:=Copy(event,i+2,length(event));
  result:=true;
 end;

 {$R-}

 procedure TThreadQueue.LogQueueDump;
  var
   i:integer;
   st:String8;
   curtime:int64;
  begin
   st:='';
   i:=first;
   while i<>last do begin
    with queue[i] do
     st:=st+UTF8.Format(#13#10'  %d) (thr:%d) %.8x -> %s:%d ',[i,callerThread,callerIP,event,tag]);
    i:=(i+1) and queueMask;
   end;
   Log.Force('Thread '+Thread.GetName(threadID)+' event queue: '+st);
   st:=''; i:=0; curTime:=CoreTime.Ticks;
   while i<delCnt do begin
    with delayed[i] do
     st:=st+UTF8.Format(#13#10'  %d) (thr:%d) %.8x -> %s:%d at %d',[i,callerThread,callerIP,event,tag,time-curtime]);
    inc(i);
   end;
   if st='' then st:='<empty>';
   Log.Force('Thread '+Thread.GetName(threadID)+' delayed event queue: '+st);
  end;

 function Hash(const st:TEventStr):byte;
  begin
   result:=Apus.Strings.FastHash(st);
  end;

 function HandlerName(event:TEventStr):TEventStr;
  begin
   if (event<>'') and (event[length(event)]='\') then SetLength(event,length(event)-1);
   result:=event.ToUpper;
  end;

 procedure SetEventHandler(event:TEventStr;handler:TEventHandler;mode:TEventMode=emInstant);
  var
   ThreadID:TThreadIdent;
   i,n:integer;
   ph:PHandler;
   caller:pointer;
  begin
   caller:=nil;
   repeat
    i:=pos(',',event);
    if i=0 then break;
    SetEventHandler(copy(event,1,i-1),handler,mode);
    delete(event,1,i);
   until false;
   event:=HandlerName(event);
   if event='' then exit;
   CritSect.Enter;
   try
    if mode<>emInstant then begin
     ThreadID:=GetCurrentThreadID;
     n:=-1;
     for i:=1 to threadCnt do
      if threads[i-1].threadID=threadID then n:=i-1;
     if n=-1 then begin
      n:=ThreadCnt; inc(ThreadCnt);
      SetLength(threads,ThreadCnt);
      threads[n].threadID:=ThreadID;
      threads[n].first:=0;
      threads[n].last:=0;
      threads[n].delcnt:=0;
     end;
    end else
     n:=-1;

    i:=hash(event);
    // look for an existing handler
    // For queued/mixed handlers thread affinity is a part of registration identity.
    ph:=handlers[i];
    while ph<>nil do begin
     if (@ph.handler=@handler) and (ph.event=event) and (ph.threadNum=n) and (ph.mode=mode) then exit;
     ph:=ph.next;
    end;
    new(ph);
    ph.event:=event;
    ph.handler:=handler;
    ph.threadNum:=n;
    ph.mode:=mode;
    ph.setFrom:=caller;
    ph.next:=handlers[i];
    handlers[i]:=ph;

   finally
    CritSect.Leave;
   end;
  end;

 procedure RemoveEventHandler(handler:TEventHandler;event:TEventStr='');
  var
   i:integer;
   ph,prev,next:PHandler;
  begin
   if event<>'' then begin
    event:=HandlerName(event);
    if event='' then exit; // an invalid filter must not remove every registration
   end;
   CritSect.Enter;
   try
    if stacksize>0 then Log.Warn('EventMan: Warning - removing event handler during signal processing, not a good style...');
    for i:=0 to 255 do
     if handlers[i]<>nil then begin
      ph:=handlers[i]; prev:=nil;
      repeat
       if (@ph.handler=@handler) and
          ((event='') or (event=ph.event)) then begin
        next:=ph.next;
        if prev=nil then handlers[i]:=next else prev.next:=next;
        dispose(ph);
        ph:=next;
       end else begin
        prev:=ph;
        ph:=ph.next;
       end;
      until ph=nil;
     end;
   finally
    CritSect.Leave;
   end;
  end;

 // Apus.Threads.onThreadFinished hook: called when a registered thread exits.
 // Removes queued/mixed handlers and discards events which can no longer be handled.
 procedure ThreadFinished(threadID:TThreadIdent;const threadName:String8);
  var
   i,n,last,removed,queued,delayed:integer;
   ph,prev,next:PHandler;
   handlerList:TEventStr;
  begin
   removed:=0;
   queued:=0;
   delayed:=0;
   handlerList:='';
   CritSect.Enter;
   try
    if finalized then exit; // e.g. LogFlush, stopped by Apus.Log after this unit is finalized
    n:=-1;
    for i:=0 to threadCnt-1 do
     if threads[i].threadID=threadID then begin
      n:=i;
      break;
     end;
    if n<0 then exit;

    for i:=0 to high(handlers) do begin
     ph:=handlers[i];
     prev:=nil;
     while ph<>nil do
      if ph.threadNum=n then begin
       if handlerList<>'' then handlerList:=handlerList+', ';
       handlerList:=handlerList+ph.event+' -> '+Conv.ToStr(@ph.handler);
       inc(removed);
       next:=ph.next;
       if prev=nil then handlers[i]:=next else prev.next:=next;
       dispose(ph);
       ph:=next;
      end else begin
       prev:=ph;
       ph:=ph.next;
      end;
    end;

    queued:=(threads[n].last-threads[n].first) and queueMask;
    delayed:=threads[n].delcnt;
    last:=threadCnt-1;
    if n<>last then begin
     threads[n]:=threads[last];
     // Handler affinity is stored as an array index, so follow the moved slot.
     for i:=0 to high(handlers) do begin
      ph:=handlers[i];
      while ph<>nil do begin
       if ph.threadNum=last then ph.threadNum:=n;
       ph:=ph.next;
      end;
     end;
    end;
    dec(threadCnt);
    SetLength(threads,threadCnt);
   finally
    CritSect.Leave;
   end;
   if (removed>0) or (queued>0) or (delayed>0) then
    Log.Warn('EventMan: thread %s (%d) exited with %d registered handler(s): %s; discarded %d queued and %d delayed event(s)',
     [threadName,threadID,removed,handlerList,queued,delayed]);
  end;

 // For internal use
 procedure HandleEvent(event:TEventStr;tag:TTag;time:int64;caller:UIntPtr=0);
  var
   i,h:integer;
   fl:boolean;
   hnd:PHandler;
   ev:TEventStr;
   trID:TThreadIdent;
   cnt:integer;
   hndlist:array[1..150] of TEventHandler;

   // A nested handler can unlink any entry while HandleEvent releases the lock.
   // Snapshot matching destinations before the first call. A one-entry bucket needs no array.
   function FollowLinks(link:PLink):boolean;
    type
     TDestination=record
      name:TEventStr;
      tag:TTag;
     end;
    var
     dest:array of TDestination;
     n,k:integer;
     destTag:TTag;
    begin
     result:=false;
     dest:=nil;
     n:=0;
     while link<>nil do begin
      if link.event=event then begin
       if link.redirect then result:=true;
       if link.keepOriginalTag then destTag:=tag else destTag:=link.tag;
       if (n=0) and (link.next=nil) then begin
        HandleEvent(link.LinkedEvent,destTag,time,caller);
        exit;
       end;
       if n=length(dest) then SetLength(dest,n*2+2);
       dest[n].name:=link.LinkedEvent;
       dest[n].tag:=destTag;
       inc(n);
      end;
      link:=link.next;
     end;
     for k:=0 to n-1 do HandleEvent(dest[k].name,dest[k].tag,time,caller);
    end;

  begin
   if tag=0 then begin
    i:=event.LastIndexOf('::');
    if i>0 then begin
     tag:=Conv.ToInt(Copy(event,i+2,length(event)));
     SetLength(event,i-1); // LastIndexOf is 1-based: cut the '::' off completely
    end;
   end;

   ev:=event;
   event:=event.ToUpper;
   trID:=GetCurrentThreadID;
   try
   repeat
    cnt:=0;
    // Look for handlers
    h:=Hash(event);
    hnd:=handlers[h];
    while hnd<>nil do begin
     if hnd.event=event then
      if (hnd.mode=emQueued) or ((hnd.mode=emMixed) and ((time>0) or (threads[hnd.threadNum].threadID<>trID))) then
          with threads[hnd.threadNum] do begin
        if time>0 then begin
         if delcnt=length(delayed) then begin
          if delcnt=0 then SetLength(delayed,32)
          else SetLength(delayed,delcnt*2);
         end;
         delayed[delcnt].event:=ev;
         delayed[delcnt].handler:=hnd.handler;
         delayed[delcnt].tag:=tag;
         delayed[delcnt].time:=time;
         delayed[delCnt].callerThread:=trID;
         delayed[delCnt].callerIP:=caller;
         inc(delcnt);
        end else begin
         queue[last].event:=ev;
         queue[last].handler:=hnd.handler;
         queue[last].tag:=tag;
         queue[last].callerThread:=trID;
         queue[last].callerIP:=caller;
         i:=0;
         while (last+1 and queueMask)=first do begin
          // Signal to the current thread
          if threads[hnd.threadNum].threadID=trID then begin
           CritSect.Leave;
           try
            HandleSignals;
           finally
            CritSect.Enter;
           end;
           break;
          end;
          if i=0 then Log.Force('EventMan: queue overflow, waiting... Thread='+Conv.ToStr(trID));
          inc(i);
          // Wait first...
          if i<50 then begin
           CritSect.Leave;
           CoreTime.Sleep(1);
           CritSect.Enter;
          end else begin
           first:=(first+1) and queueMask;
           Log.Force('EventMan: wait finished, event: '+ev+', handler: '+Conv.ToHex(UIntPtr(@hnd.handler),8));
           LogQueueDump;
           CoreTime.Sleep(500);
           //HandleEvent('Error\EventMan\QueueOverflow',TTag(threadID),0,caller);
          end;
         end;
         if i>0 then Log.Force('EventMan: waited '+Conv.ToStr(i)+' times');
         last:=(last+1) and queueMask;
        end;
      end else begin
       if cnt<150 then inc(cnt);
       hndlist[cnt]:=hnd.handler;
      end;
     hnd:=hnd.next;
    end;
    CritSect.Leave;
    try
     // Handler calls are moved into safe code to achieve reentrancy
     for i:=1 to cnt do
      try
       hndList[i](ev,tag);
      except
        on e:exception do Log.Force('Error in event handler: '+ev+' - '+ExMsg(e));
      end;
    finally
     CritSect.Enter;
    end;

    if (links[h]<>nil) and FollowLinks(links[h]) then break;

    // Move on to a more general event
    fl:=true;
    for i:=length(event) downto 1 do
     if event[i]='\' then begin
      SetLength(event,i-1);
      fl:=false;
      break;
     end;
   until fl;

   finally
{    dec(StackSize);
    if stacksize=0 then stacklog:='';}
   end;
  end;

 procedure Signal(event:TEventStr;tag:TTag=0);
  var
   callerIP:UIntPtr; // address the procedure is called from
  begin
   if event='' then exit;
   {$IFDEF CPU386}
   asm
    mov eax,[ebp+4]
    mov callerIP,eax
   end;
   {$ELSE}
   callerIP:=0;
   {$ENDIF}
   CritSect.Enter;
   try
    HandleEvent(event,tag,0,callerIP);
   finally
    CritSect.Leave;
   end;
  end;

 procedure DelayedSignal(event:TEventStr;delay:integer;tag:TTag=0);
  var
   callerIP:UIntPtr; // address the procedure is called from
  begin
   {$IFDEF CPU386}
   asm
    mov eax,[ebp+4]
    mov callerIP,eax
   end;
   {$ELSE}
   callerIP:=0;
   {$ENDIF}
   CritSect.Enter;
   try
    HandleEvent(event,tag,CoreTime.Ticks+delay,callerIP);
   finally
    CritSect.Leave;
   end;
  end;

 procedure HandleSignals;
  type
   TCall=record
    proc:TEventHandler;
    event:TEventStr;
    tag:TTag;
   end;
   { TThreadQueue }
  var
   ID:TThreadIdent;
   t:int64;
   i,j:integer;
   calls:array[1..100] of TCall;
   count:integer;
  begin
   CritSect.Enter;
   try
    ID:=GetCurrentThreadID;
    count:=0;
    for i:=1 to threadCnt do // pick the current thread queue
     if threads[i-1].threadID=ID then with threads[i-1] do begin
      while first<>last do begin
       if count=100 then break;
       inc(count);
       calls[count].proc:=queue[first].handler;
       calls[count].event:=queue[first].event;
       calls[count].tag:=queue[first].tag;
       first:=(first+1) and queueMask;
      end;
      if delcnt>0 then begin
       t:=CoreTime.Ticks; j:=0;
       while j<delcnt do begin
        if delayed[j].time<t then begin
         if count=100 then break;
         inc(count);
         calls[count].proc:=delayed[j].handler;
         calls[count].event:=delayed[j].event;
         calls[count].tag:=delayed[j].tag;
         dec(delcnt);
         if j<>delcnt then delayed[j]:=delayed[delcnt];
         delayed[delcnt].event:='';
        end else inc(j);
       end;
      end;
      break;
     end;
   finally
    CritSect.Leave;
   end;
   for i:=1 to count do try
    calls[i].proc(calls[i].event,calls[i].tag);
    except
      on e:exception do Log.Force(UTF8.Format('Error in handling event: %s:%d Thread: %s - %s ',
        [calls[i].event,calls[i].tag,GetThreadName,ExMsg(e)]));
    end;
  end;

 procedure Link(event,newEvent:TEventStr;tag:TTag=-1;redirect:boolean=false);
  var
   n:byte;
   link:PLink;
  begin
   CritSect.Enter;
   try
    event:=event.ToUpper;
    n:=Hash(event);
    new(link);
    link.next:=links[n];
    links[n]:=link;

    link.event:=event;
    link.LinkedEvent:=newEvent;
    link.tag:=tag;
    link.redirect:=redirect;
    link.keepOriginalTag:=tag=-1;
   finally
    CritSect.Leave;
   end;
  end;

 // For internal use
 procedure DeleteLink(hash:byte;var prev,link:PLink);
  var
   s:PLink;
  begin
   s:=link.next;
   if prev<>nil then begin
    prev.next:=link.next;
   end else links[hash]:=link.next;
   Dispose(link);
   link:=s;
  end;

 procedure Unlink(event,linkedEvent:TEventStr);
  var
   n:byte;
   prev,link:PLink;
  begin
   event:=event.ToUpper;
   n:=Hash(event);
   CritSect.Enter;
   try
    prev:=nil; link:=links[n];
    if link=nil then exit;
    linkedEvent:=linkedEvent.ToUpper;
    repeat
     if (link.event=event) and
        (link.LinkedEvent.ToUpper=linkedEvent) then
      DeleteLink(n,prev,link)
     else begin
      prev:=link;
      link:=link.next;
     end;
    until link=nil;
   finally
    CritSect.Leave;
   end;
  end;

 procedure UnlinkAll(event:TEventStr='');
  var
   i:integer;
   prev,link:PLink;
   prefix:TEventStr;
  begin
   if event<>'' then begin
    event:=HandlerName(event);
    if event='' then exit;
    prefix:=event+'\';
   end;
   CritSect.Enter;
   try
    for i:=0 to 255 do
     if links[i]<>nil then begin
      prev:=nil; link:=links[i];
      repeat
       if (event='') or (link.event=event) or link.event.StartsWith(prefix) then
        DeleteLink(i,prev,link)
       else begin
        prev:=link;
        link:=link.next;
       end;
      until link=nil;
     end;
   finally
    CritSect.Leave;
   end;
  end;

 //procedure LinkProc(event:TEventStr;handler:TProcedure); // TODO: fix string type mismatch
{ begin
   Link(event,'Event\CallProc',TTag(@handler),true);
  end;}

{ procedure LinkProc(event:TEventStr;handler:TObjProcedure); overload;
  begin
   Link(event,'Event\CallObjProc',TTag(@handler),true);
  end;}

 procedure EventHandler(event:TEventStr;tag:TTag);
  var
   p1:TProcedure;
  begin
   event:=copy(event,7,100);
   if event.Same('CallProc') then begin
    p1:=TProcedure(tag);
    p1;
   end;
  end;

initialization
 critSect.Init('EventMan',300);
 onThreadFinished:=ThreadFinished;
 SetEventHandler('Event',EventHandler);

finalization
 critSect.Enter;
 finalized:=true;
 onThreadFinished:=nil;
 critSect.Leave;
 // critSect is intentionally not destroyed: a thread that stops after this unit is finalized
 // may still be entering ThreadFinished. The process is exiting, the OS releases the lock.
end.

