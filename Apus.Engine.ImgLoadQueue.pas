// Background image preparation: files are read through the VFS and decoded on worker threads.
// The caller takes the result explicitly, as a plain image or as a texture.
//
// Copyright (C) 2019 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit Apus.Engine.ImgLoadQueue;
interface
uses Apus.Core, Apus.Images, Apus.Engine.Resources, Apus.Engine.ImageTools;

type
  {$SCOPEDENUMS ON}
  TImageRequestStatus=(
    Pending,    // queued, or being read and decoded on a worker thread
    Ready,      // prepared, waiting for the caller to take it
    Taken,      // the caller took the prepared image
    Failed,     // reading or decoding failed, see ErrorMessage
    Cancelled); // cancelled, the prepared data was discarded
  {$SCOPEDENUMS OFF}

  // One image file prepared in the background. The request owns the prepared image
  // until a Take call hands it over. Any thread can poll, wait, take or cancel it.
  IImageRequest=interface ['{9D3C2B61-4E7A-4F15-A0C8-6B1E5D2F7A43}']
    function GetStatus:TImageRequestStatus;
    function GetErrorMessage:String8;
    // Wait until the preparation ends; a timeout returns Pending
    function WaitFor(timeoutMs:cardinal=$FFFFFFFF):TImageRequestStatus;
    // Take the prepared image (the caller frees it), nil unless Ready
    function Take:TPreparedFileImage;
    // Take it as a texture by the rules of LoadImageFromFile (see CreateFileTexture):
    // an already loaded image is shared, otherwise a new file image is registered.
    // The texture is uploaded on first use, or right away with gfx.resMan.MakeOnline.
    // nil unless Ready; fails like LoadImageFromFile (raises, or nil with liffNoFail).
    function TakeTexture(flags:cardinal=0;forceFormat:TImagePixelFormat=ipfNone):TTexture;
    // Discard a pending or prepared result. A worker busy with it drops it when done.
    procedure Cancel;
    property Status:TImageRequestStatus read GetStatus;
    property ErrorMessage:String8 read GetErrorMessage;
  end;

  // Queue an image file for background preparation. A name without extension selects
  // its file as LoadImageFromFile does. Workers start when there is work and exit when
  // the queue is empty. The file is always read: sharing with already loaded images
  // happens when the result is taken as a texture.
  function RequestImage(const fname:String8):IImageRequest;

implementation
uses SysUtils, Apus.Threads;

const
  MAX_WORKERS=2;

type
  // Queue side of a request
  IQueuedImage=interface(IImageRequest) ['{5B0E1F7C-2D3A-4C8E-9F61-7A4D2E8B3C90}']
    procedure Prepare; // worker thread
  end;

  TImageRequest=class(TInterfacedObject,IQueuedImage)
  private
    fName,fError:String8;
    fStatus:TImageRequestStatus;
    fPrepared:TPreparedFileImage;
    fDone:TLightweightEvent; // set when the status leaves Pending
    procedure Finish(status:TImageRequestStatus;const errorText:String8='');
  public
    constructor Create(const name:String8);
    destructor Destroy; override;
    function GetStatus:TImageRequestStatus;
    function GetErrorMessage:String8;
    function WaitFor(timeoutMs:cardinal):TImageRequestStatus;
    function Take:TPreparedFileImage;
    function TakeTexture(flags:cardinal;forceFormat:TImagePixelFormat):TTexture;
    procedure Cancel;
    procedure Prepare;
  end;

var
  lock:TLock; // the queue, the worker slots and the state of every request
  pending:array of IQueuedImage; // FIFO
  workers:array[1..MAX_WORKERS] of IThread;
  busy:array[1..MAX_WORKERS] of boolean; // a worker runs in this slot
  stopped:boolean;

constructor TImageRequest.Create(const name:String8);
begin
  inherited Create;
  fName:=name;
  fStatus:=TImageRequestStatus.Pending;
  fDone.Init;
end;

destructor TImageRequest.Destroy;
begin
  fPrepared.Free;
  inherited;
end;

// Caller holds the lock
procedure TImageRequest.Finish(status:TImageRequestStatus;const errorText:String8);
begin
  fStatus:=status;
  fError:=errorText;
  fDone.SetEvent;
end;

function TImageRequest.GetStatus:TImageRequestStatus;
begin
  lock.Enter;
  try
    result:=fStatus;
  finally
    lock.Leave;
  end;
end;

function TImageRequest.GetErrorMessage:String8;
begin
  lock.Enter;
  try
    result:=fError;
  finally
    lock.Leave;
  end;
end;

function TImageRequest.WaitFor(timeoutMs:cardinal):TImageRequestStatus;
var
  deadline,left:int64;
begin
  deadline:=CoreTime.Ticks+timeoutMs;
  repeat
    result:=GetStatus;
    if result<>TImageRequestStatus.Pending then exit;
    if timeoutMs=$FFFFFFFF then left:=timeoutMs
      else left:=deadline-CoreTime.Ticks;
    if left<=0 then exit;
    fDone.WaitFor(cardinal(left)); // may wake early: the status decides
  until false;
end;

function TImageRequest.Take:TPreparedFileImage;
begin
  lock.Enter;
  try
    result:=fPrepared; // only a Ready request has it
    if result=nil then exit;
    fPrepared:=nil;
    fStatus:=TImageRequestStatus.Taken;
  finally
    lock.Leave;
  end;
end;

function TImageRequest.TakeTexture(flags:cardinal;forceFormat:TImagePixelFormat):TTexture;
var
  prepared:TPreparedFileImage;
begin
  prepared:=Take;
  if prepared=nil then exit(nil);
  try
    result:=CreateFileTexture(prepared,flags,forceFormat);
  finally
    prepared.Free;
  end;
end;

procedure TImageRequest.Cancel;
var
  prepared:TPreparedFileImage;
begin
  lock.Enter;
  try
    if not (fStatus in [TImageRequestStatus.Pending,TImageRequestStatus.Ready]) then exit;
    prepared:=fPrepared;
    fPrepared:=nil;
    Finish(TImageRequestStatus.Cancelled);
  finally
    lock.Leave;
  end;
  prepared.Free;
end;

procedure TImageRequest.Prepare;
var
  prepared:TPreparedFileImage;
  errorText:String8;
begin
  if GetStatus<>TImageRequestStatus.Pending then exit; // cancelled while queued
  prepared:=nil;
  errorText:='';
  try
    prepared:=TPreparedFileImage.Prepare(fName);
  except
    on e:Exception do errorText:=ExceptionMsg(e);
  end;
  lock.Enter;
  try
    if fStatus=TImageRequestStatus.Pending then
      if prepared<>nil then begin
        fPrepared:=prepared;
        prepared:=nil;
        Finish(TImageRequestStatus.Ready);
      end else
        Finish(TImageRequestStatus.Failed,errorText);
  finally
    lock.Leave;
  end;
  prepared.Free; // cancelled meanwhile
end;

// Takes jobs until the queue is empty, then frees its slot and exits
function LoadWorker(ctx:TThreadContext):UIntPtr;
var
  slot:integer;
  job:IQueuedImage;
begin
  result:=0;
  slot:=integer(UIntPtr(ctx.Parameter));
  repeat
    lock.Enter;
    try
      if stopped or (length(pending)=0) then begin
        busy[slot]:=false;
        exit;
      end;
      job:=pending[0];
      Delete(pending,0,1);
    finally
      lock.Leave;
    end;
    job.Prepare;
    job:=nil;
  until false;
end;

// Start one more worker if the queued jobs outnumber the running ones. Caller holds the lock.
procedure AddWorkerIfNeeded;
var
  i,running:integer;
begin
  running:=0;
  for i:=1 to MAX_WORKERS do
    if busy[i] then inc(running);
  if length(pending)<=running then exit;
  for i:=1 to MAX_WORKERS do
    if not busy[i] then begin
      busy[i]:=true;
      workers[i]:=Thread.Start('ImageLoad%',TThreadFunc(@LoadWorker),pointer(UIntPtr(i)));
      exit;
    end;
end;

function RequestImage(const fname:String8):IImageRequest;
var
  job:IQueuedImage;
  accepted:boolean;
begin
  job:=TImageRequest.Create(fname);
  result:=job;
  lock.Enter;
  try
    accepted:=not stopped;
    if accepted then begin
      SetLength(pending,length(pending)+1);
      pending[high(pending)]:=job;
      AddWorkerIfNeeded;
    end;
  finally
    lock.Leave;
  end;
  if not accepted then job.Cancel;
end;

procedure StopWorkers;
var
  i:integer;
  jobs:array of IQueuedImage;
begin
  lock.Enter;
  try
    stopped:=true;
    jobs:=pending;
    pending:=nil;
  finally
    lock.Leave;
  end;
  for i:=0 to high(jobs) do jobs[i].Cancel;
  for i:=1 to MAX_WORKERS do
    if workers[i]<>nil then begin
      workers[i].Wait;
      workers[i]:=nil;
    end;
end;

initialization
  lock.Init('ImgLoadQueue');
finalization
  StopWorkers;
  lock.Cleanup;
end.
