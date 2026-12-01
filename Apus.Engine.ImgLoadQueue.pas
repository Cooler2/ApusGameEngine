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
  // its file as LoadImageFromFile does. Workers (a TWorkPool) start when there is work and
  // exit after a while without it. The file is always read: sharing with already loaded images
  // happens when the result is taken as a texture.
  function RequestImage(const fname:String8):IImageRequest;

implementation
uses SysUtils, Apus.Threads, Apus.WorkPool;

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

  // OnDrop of the pool needs a method: a class method serves without an instance
  TQueueHooks=class
    class procedure Drop(const item:TWorkItem);
  end;

var
  lock:TLock; // the pool reference and the state of every request
  pool:TWorkPool; // FIFO (all priorities equal); nil once stopped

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

// A queued item holds one reference to its request in item.data: these take it over
function TakeJob(const item:TWorkItem):IQueuedImage;
begin
  result:=nil;
  pointer(result):=item.data;
end;

// Worker thread: prepare one request
procedure PrepareJob(const item:TWorkItem);
begin
  TakeJob(item).Prepare;
end;

// Dropped unprocessed (only when the pool is destroyed)
class procedure TQueueHooks.Drop(const item:TWorkItem);
begin
  TakeJob(item).Cancel;
end;

function RequestImage(const fname:String8):IImageRequest;
var
  job:IQueuedImage;
  ref:pointer;
  accepted:boolean;
begin
  job:=TImageRequest.Create(fname);
  result:=job;
  ref:=nil;
  IQueuedImage(ref):=job; // the reference the queued item holds
  lock.Enter;
  try
    accepted:=(pool<>nil) and pool.Add(0,0,ref);
  finally
    lock.Leave;
  end;
  if not accepted then begin
    IQueuedImage(ref):=nil;
    job.Cancel;
  end;
end;

procedure StopWorkers;
var
  p:TWorkPool;
begin
  lock.Enter;
  try
    p:=pool;
    pool:=nil;
  finally
    lock.Leave;
  end;
  // outside the lock: running workers need it to finish their requests
  p.Free; // pending requests are cancelled through OnDrop
end;

initialization
  lock.Init('ImgLoadQueue');
  pool:=TWorkPool.Create('ImageLoad',PrepareJob,MAX_WORKERS);
  pool.OnDrop:=TQueueHooks.Drop;
finalization
  StopWorkers;
  lock.Cleanup;
end.
