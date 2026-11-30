// Background image and texture preparation through the VFS.
// Texture requests prepare data on worker threads and upload it explicitly.
//
// Copyright (C) 2019 Ivan Polyacov, Apus Software (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Game Engine (https://github.com/Cooler2/ApusGameEngine)

unit Apus.Engine.ImgLoadQueue;
interface
uses Apus.Core, Apus.Images, Apus.Engine.Resources;

type
  // How GetImageFromQueue handles unfinished legacy jobs. Every mode returns
  // the borrowed raw image when decoding has already completed.
  TQueueRequestMode=(
    qrmWait,          // wait for the result and give a queued job priority
    qrmReturnSource,  // copy the source to imageSource while decoding, otherwise wait
    qrmAbort,         // cancel the unfinished job and return nil
    qrmIgnore);       // return nil immediately and let the job continue

  {$SCOPEDENUMS ON}
  TTextureLoadStatus=(
    Pending,          // queued or preparing data on a worker thread
    ReadyForUpload,   // CPU data prepared, awaiting the caller's Upload
    Uploading,        // the graphics thread is creating and uploading the texture
    Ready,            // Upload succeeded and returned the caller's texture reference
    Failed,           // preparation or upload failed, see ErrorMessage
    Cancelled);       // the request was cancelled and its prepared data discarded
  {$SCOPEDENUMS OFF}

  // The request owns its CPU data. A successful Upload returns the caller's
  // texture reference; release it with FreeImage. The request keeps no GPU objects.
  ITextureLoadRequest=interface ['{326E43AA-75D2-4F85-8BE1-247608015E3A}']
    // Polls the current stage without waiting for file, decoder or GL work.
    function GetStatus:TTextureLoadStatus;
    function GetErrorMessage:String8;
    // Wait for background preparation only. A timeout can return Pending.
    function WaitForPreparation(timeoutMs:cardinal=$FFFFFFFF):TTextureLoadStatus;
    // Explicit, one-shot upload on the graphics thread. Returns nil unless ready
    // for upload, or if creation/upload fails. Check Status and ErrorMessage.
    function Upload:TTexture;
    // Discard pending/prepared data. An upload already in progress can finish.
    procedure Cancel;
    property Status:TTextureLoadStatus read GetStatus;
    property ErrorMessage:String8 read GetErrorMessage;
  end;

  // Prepare a standalone file texture in the background. Flags are the liff*
  // options (e.g. liffSRGB and liffMipMaps). System-memory-only images use
  // QueueFileLoad instead. Workers start lazily if not already running.
  function RequestTexture(const fname:String8;flags:cardinal=0;
    forceFormat:TImagePixelFormat=ipfNone):ITextureLoadRequest;

threadvar
  imageSource:ByteArray; // copy returned by qrmReturnSource while decoding

  // Legacy preload. Ready raw images are borrowed and stay valid until shutdown.
  procedure QueueFileLoad(fname:String8);
  procedure StartLoadingThreads(unpackThreadsNum:integer=2);
  // Waits for queued images by default; qrmIgnore polls without waiting.
  function GetImageFromQueue(fname:String8;mode:TQueueRequestMode=qrmWait):TRawImage;

implementation
uses Classes, SysUtils, SyncObjs, Apus.Lib, Apus.Strings, Apus.Threads, Apus.GfxFormats,
  Apus.Engine.API, Apus.Engine.ImageTools;

type
  TImageJob=class;

  IImageJob=interface ['{038C342E-7EAD-44C7-91F6-C2373F990D6E}']
    function GetJob:TImageJob;
  end;

  // The queue, the worker and the request handle can share the same job. The
  // last reference releases the completion event and any remaining CPU data.
  TImageJob=class(TInterfacedObject,IImageJob,ITextureLoadRequest)
  private
    fName,fError:String8;
    fStatus:TTextureLoadStatus;
    fDone:TEvent;
    fTextureRequest:boolean;
    fFlags:cardinal;
    fForceFormat:TImagePixelFormat;
    fPrepared:TPreparedFileImage;
    fSource:ByteArray;
    fImage:TRawImage;
    procedure Finish(status:TTextureLoadStatus;const errorText:String8='');
    function ReadLegacyImage:TRawImage;
    procedure Prepare;
  public
    constructor Create(const name:String8;textureRequest:boolean);
    destructor Destroy; override;
    function GetJob:TImageJob;
    function GetStatus:TTextureLoadStatus;
    function GetErrorMessage:String8;
    function WaitForPreparation(timeoutMs:cardinal):TTextureLoadStatus;
    function Upload:TTexture;
    procedure Cancel;
  end;

var
  queueLock:TLock;
  workAvailable:TEvent;
  pending,legacy:TInterfaceList;
  workers:array[1..4] of IThread;
  stopping:boolean;

constructor TImageJob.Create(const name:String8;textureRequest:boolean);
begin
  inherited Create;
  fName:=name;
  fTextureRequest:=textureRequest;
  fStatus:=TTextureLoadStatus.Pending;
  fDone:=TEvent.Create(nil,true,false,'');
end;

destructor TImageJob.Destroy;
begin
  fImage.Free;
  fPrepared.Free;
  fDone.Free;
  inherited;
end;

function TImageJob.GetJob:TImageJob;
begin
  result:=self;
end;

function TImageJob.GetStatus:TTextureLoadStatus;
begin
  queueLock.Enter;
  try
    result:=fStatus;
  finally
    queueLock.Leave;
  end;
end;

function TImageJob.GetErrorMessage:String8;
begin
  queueLock.Enter;
  try
    result:=fError;
  finally
    queueLock.Leave;
  end;
end;

function TImageJob.WaitForPreparation(timeoutMs:cardinal):TTextureLoadStatus;
begin
  fDone.WaitFor(timeoutMs);
  result:=GetStatus;
end;

// Caller holds queueLock.
procedure TImageJob.Finish(status:TTextureLoadStatus;const errorText:String8);
begin
  fStatus:=status;
  fError:=errorText;
  fDone.SetEvent;
end;

procedure TImageJob.Cancel;
var
  prepared:TPreparedFileImage;
begin
  queueLock.Enter;
  try
    if not (fStatus in [TTextureLoadStatus.Pending,TTextureLoadStatus.ReadyForUpload]) then exit;
    prepared:=fPrepared;
    fPrepared:=nil;
    fSource:=nil;
    Finish(TTextureLoadStatus.Cancelled);
  finally
    queueLock.Leave;
  end;
  prepared.Free;
end;

function TImageJob.ReadLegacyImage:TRawImage;
var
  data:ByteArray;
begin
  result:=nil;
  data:=Files.LoadAsBytes(fName);
  if length(data)<30 then raise EError.Create('Bad image file: '+fName);
  queueLock.Enter;
  try
    if fStatus<>TTextureLoadStatus.Pending then exit;
    fSource:=data;
  finally
    queueLock.Leave;
  end;
  try
    case CheckImageFormat(data) of
      ifTGA:LoadTGA(data,result,true);
      ifJPEG:LoadJPEG(data,result);
      ifPNG:LoadPNG(data,result);
      ifWebP:LoadWebP(data,result);
      ifPVR:LoadPVR(data,result,true);
      ifDDS:LoadDDS(data,result,true);
    else
      raise EError.Create('Image format not supported for preload: '+fName);
    end;
    if result=nil then raise EError.Create('Image decoder returned no pixels: '+fName);
  except
    result.Free;
    raise;
  end;
end;

procedure TImageJob.Prepare;
var
  prepared:TPreparedFileImage;
  image:TRawImage;
  errorText:String8;
begin
  if GetStatus<>TTextureLoadStatus.Pending then exit;
  prepared:=nil;
  image:=nil;
  errorText:='';
  try
    try
      if fTextureRequest then prepared:=TPreparedFileImage.Prepare(fName)
        else image:=ReadLegacyImage;
    except
      on e:Exception do errorText:=ExceptionMsg(e);
    end;
    queueLock.Enter;
    try
      fSource:=nil;
      if fStatus<>TTextureLoadStatus.Pending then exit;
      if prepared<>nil then begin
        fPrepared:=prepared;
        prepared:=nil;
        Finish(TTextureLoadStatus.ReadyForUpload);
      end else if image<>nil then begin
        fImage:=image;
        image:=nil;
        Finish(TTextureLoadStatus.Ready);
      end else
        Finish(TTextureLoadStatus.Failed,errorText);
    finally
      queueLock.Leave;
    end;
  finally
    image.Free;
    prepared.Free;
  end;
end;

function TImageJob.Upload:TTexture;
var
  prepared:TPreparedFileImage;
  errorText:String8;
  tex:TTexture;
begin
  result:=nil;
  queueLock.Enter;
  try
    if fStatus<>TTextureLoadStatus.ReadyForUpload then exit;
    prepared:=fPrepared;
    fPrepared:=nil;
    fStatus:=TTextureLoadStatus.Uploading;
  finally
    queueLock.Leave;
  end;
  errorText:='';
  tex:=nil;
  try
    try
      tex:=prepared.CreateTexture(fFlags,fForceFormat);
      if tex=nil then raise EError.Create('Cannot create texture: '+fName);
      gfx.resMan.MakeOnline(tex);
      result:=tex;
    except
      on e:Exception do begin
        errorText:=ExceptionMsg(e);
        FreeImage(tex);
      end;
    end;
  finally
    prepared.Free;
    queueLock.Enter;
    try
      if result<>nil then Finish(TTextureLoadStatus.Ready)
        else Finish(TTextureLoadStatus.Failed,errorText);
    finally
      queueLock.Leave;
    end;
  end;
end;

procedure LoadWorker;
var
  job:IImageJob;
begin
  while true do begin
    queueLock.Enter;
    try
      if stopping then exit;
      if pending.Count>0 then begin
        job:=pending[0] as IImageJob;
        pending.Delete(0);
      end else
        workAvailable.ResetEvent;
    finally
      queueLock.Leave;
    end;
    if job=nil then workAvailable.WaitFor($FFFFFFFF)
    else begin
      job.GetJob.Prepare;
      job:=nil;
    end;
  end;
end;

// Caller holds queueLock.
procedure StartWorkers(count:integer);
var
  i:integer;
begin
  for i:=1 to count do
    if workers[i]=nil then workers[i]:=Thread.Start('ImageLoad%',TThreadProc(@LoadWorker));
end;

procedure StartLoadingThreads(unpackThreadsNum:integer);
begin
  queueLock.Enter;
  try
    if not stopping then StartWorkers(Clamp(unpackThreadsNum,1,high(workers)));
  finally
    queueLock.Leave;
  end;
end;

// Caller holds queueLock.
procedure Enqueue(const job:IImageJob);
begin
  if workers[low(workers)]=nil then StartWorkers(2);
  pending.Add(job);
  workAvailable.SetEvent;
end;

function RequestTexture(const fname:String8;flags:cardinal;forceFormat:TImagePixelFormat):ITextureLoadRequest;
var
  job:TImageJob;
begin
  if Bits.HasAny(flags,liffSysMem) then raise EError.Create('RequestTexture requires a GPU texture');
  job:=TImageJob.Create(fname,true);
  result:=job;
  job.fFlags:=flags and not cardinal(liffNoFail);
  job.fForceFormat:=forceFormat;
  queueLock.Enter;
  try
    if stopping then job.Finish(TTextureLoadStatus.Cancelled)
    else Enqueue(job as IImageJob);
  finally
    queueLock.Leave;
  end;
end;

// Caller holds queueLock.
function FindLegacy(const fname:String8):integer;
begin
  for result:=0 to legacy.Count-1 do
    if (legacy[result] as IImageJob).GetJob.fName.Same(fname) then exit;
  result:=-1;
end;

procedure QueueFileLoad(fname:String8);
var
  index:integer;
  job:IImageJob;
begin
  fname:=Files.FixName(fname);
  queueLock.Enter;
  try
    if stopping then exit;
    index:=FindLegacy(fname);
    if index>=0 then begin
      job:=legacy[index] as IImageJob;
      if job.GetJob.fStatus<>TTextureLoadStatus.Failed then exit;
      legacy.Delete(index);
    end;
    job:=TImageJob.Create(fname,false);
    Enqueue(job);
    legacy.Add(job);
  finally
    queueLock.Leave;
  end;
end;

function GetImageFromQueue(fname:String8;mode:TQueueRequestMode):TRawImage;
var
  job:IImageJob;
  item:TImageJob;
  index:integer;
  source:ByteArray;
begin
  result:=nil;
  fname:=Files.FixName(fname);
  queueLock.Enter;
  try
    index:=FindLegacy(fname);
    if index<0 then exit;
    job:=legacy[index] as IImageJob;
    item:=job.GetJob;
    if item.fStatus=TTextureLoadStatus.Ready then exit(item.fImage);
    case mode of
      qrmIgnore:exit;
      qrmAbort:begin
        item.fSource:=nil;
        item.Finish(TTextureLoadStatus.Cancelled);
        legacy.Delete(index);
        index:=pending.IndexOf(job);
        if index>=0 then pending.Delete(index);
        exit;
      end;
      qrmReturnSource:source:=item.fSource;
      qrmWait:begin
        index:=pending.IndexOf(job);
        if index>0 then begin
          pending.Delete(index);
          pending.Insert(0,job);
        end;
      end;
    end;
  finally
    queueLock.Leave;
  end;
  if source<>nil then imageSource:=Copy(source)
  else if item.WaitForPreparation($FFFFFFFF)=TTextureLoadStatus.Ready then
    result:=item.fImage;
end;

procedure StopLoadingThreads;
var
  i:integer;
begin
  queueLock.Enter;
  try
    stopping:=true;
    workAvailable.SetEvent;
  finally
    queueLock.Leave;
  end;
  for i:=low(workers) to high(workers) do
    if workers[i]<>nil then begin
      workers[i].Wait;
      workers[i]:=nil;
    end;
  for i:=0 to pending.Count-1 do
    (pending[i] as IImageJob).GetJob.Cancel;
end;

initialization
  queueLock.Init('ImgLoadQueue');
  pending:=TInterfaceList.Create;
  legacy:=TInterfaceList.Create;
  workAvailable:=TEvent.Create(nil,true,false,'');
finalization
  StopLoadingThreads;
  pending.Free;
  legacy.Free;
  workAvailable.Free;
  queueLock.Cleanup;
end.
