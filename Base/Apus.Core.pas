// Core low-level utilities - fundamental building blocks needed by almost every program
//
// SCOPE: Basic functionality required by nearly all applications - types, CPU detection,
// essential math/memory/bit operations, exceptions, stack traces, high-precision time.
// This is the foundation module that provides primitives used everywhere.
//
// ADD HERE: Universal utilities with zero/minimal dependencies that solve common problems.
// DON'T ADD: Domain-specific functionality (strings, files, networking, UI, etc.)
//
// Contains: Basic types (String8, UIntPtr, half), CPU detection, math (Min/Max/Clamp/Lerp),
// memory operations (Mem scope), bit manipulation (Bits scope), exceptions with stack traces,
// stack inspection (Stack scope), high-precision time (Time scope), spinlocks.
//
// Copyright (C) Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)

{$I defines.inc}
unit Apus.Core;
{$Q-} // overflow checks off: bit tricks like NextPow2 rely on unsigned wraparound
interface
uses SysUtils, Types;

{$SCOPEDENUMS ON}
type
  TCPUType = (X86, ARM);

const
  {$IFDEF CPUX86}
  CPU_TYPE = TCPUType.X86;
  CPU_BIT  = 32;
  {$ENDIF}
  {$IFDEF CPUX64}
  CPU_TYPE = TCPUType.X86;
  CPU_BIT  = 64;
  {$ENDIF}
  {$IFDEF CPUARM64}
  CPU_TYPE = TCPUType.ARM;
  CPU_BIT  = 64;
  {$ENDIF}

  {$IFDEF MSWINDOWS}
  PathSeparator='\';
  LineBreak=#13#10;
  {$ELSE}
  PathSeparator='/';
  LineBreak=#10;
  {$ENDIF}
  MAX_FLOAT = 3.4E38;
  MIN_FLOAT = 1.18E-38;
  MAX_INT64 = $7FFFFFFFFFFFFFFF;
  MAX_UINT64 = $FFFFFFFFFFFFFFFF;
  MAX_ROW_INDEX = $00FFFFFF; // 16M items is enough for practical scanline indexing

type
  // =============================================================================
  // Basic types
  // =============================================================================

  // Integer type aliases
  DWORD = cardinal;
  QWORD = uint64;

  // Pointer-sized unsigned integer
  {$IF not Declared(UIntPtr)}
  UIntPtr = NativeUInt;
  {$IFEND}
  PtrUInt = UIntPtr;

  // Thread identifier (native uint on all platforms).
  // System.TThreadID's underlying representation differs per platform (cardinal on
  // MSWINDOWS, PtrUInt on Linux, a pointer on Darwin/BSD) which forces casts at every
  // use site. GetCurrentThreadID converts to this uniform type once, at the source.
  TThreadIdent = UIntPtr;

  // 8-bit string (UTF-8 encoding)
  Char8 = UTF8Char;
  String8 = UTF8String;
  PString8 = ^String8;

  // 16-bit string (UTF-16 or UCS-2)
  {$IFDEF UNICODE}
  Char16 = Char;
  String16 = UnicodeString;
  {$ELSE}
  Char16 = WideChar;
  String16 = WideString;
  {$ENDIF}
  PString16 = ^String16;

  // 32-bit string (UCS-4): ZERO-INDEXED (0-indexed)!
  String32 = UCS4String;
  PString32 = ^String32;
  Char32 = UCS4Char;

  // Array types
  ByteArray = {$IF Declared(TBytes)}TBytes{$ELSE}array of byte{$IFEND};
  WordArray = array of word;
  IntArray = array of integer;
  UIntArray = array of cardinal;
  SingleArray = array of single;
  FloatArray = array of double;
  PointerArray = array of pointer;
  VariantArray = array of variant;
  TObjectArray = array of TObject;

  // Zero-based pointer-to-row helpers for typed buffer indexing:
  // PCardinalRow(data)^[i], PWordRow(data)^[i], etc.
  TByteRow = array[0..MAX_ROW_INDEX] of byte;
  PByteRow = ^TByteRow;
  TWordRow = array[0..MAX_ROW_INDEX] of word;
  PWordRow = ^TWordRow;
  TIntRow = array[0..MAX_ROW_INDEX] of integer;
  PIntRow = ^TIntRow;
  TCardinalRow = array[0..MAX_ROW_INDEX] of cardinal;
  PCardinalRow = ^TCardinalRow;
  TSingleRow = array[0..MAX_ROW_INDEX] of single;
  PSingleRow = ^TSingleRow;
  
  // Dynamic array helpers
  IntArrayHelper = record helper for IntArray
    function IndexOf(value:integer):integer;
    function Contains(value:integer):boolean;
    procedure Add(value:integer);
    function Remove(value:integer):boolean;
  end;

  // String arrays
  Strings8 = array of String8;
  Strings16 = array of String16;
  Strings32 = array of String32;
  Strings = array of string;

  // Short string
  ShortStr = string[31];

  // Procedure types
  {$IF not Declared(TProcedure)}
  TProcedure = procedure;
  {$ELSE}
  TProcedure = SysUtils.TProcedure;
  {$ENDIF}
  TObjProcedure = procedure of object;

  TPoint = Types.TPoint;
  PPoint = Types.PPoint;
  TRect = Types.TRect;
  PRect = Types.PRect;
  TSize = Types.TSize;

  // 128-bit vector data
  m128 = record
    case byte of
      0: (x,y,z,t:single);
      1: (b:array[0..15] of byte);
      2: (w:array[0..7] of word);
      3: (dw:array[0..3] of dword);
      4: (qw:array[0..1] of qword);
      5: (f:array[0..3] of single);
      6: (d:array[0..1] of double);
  end;

  // 16-bit floating point value (half-precision)
  half = record
    value:word;
    class operator Implicit(const f:single):half;
    class operator Implicit(const h:half):single;
  end;

  // =============================================================================
  // CPU features detection
  // =============================================================================
  TCPUFeatures = record
    version:cardinal;
    flags1,flags2,flags3:cardinal; // EDX, ECX and EBX flags from CPUID
    MMX:boolean;
    SSE:boolean;
    SSE2,SSE3,SSSE3,SSE4,SSE42:boolean;
    AVX,AVX2:boolean;
    AES,RDRAND:boolean;
    HYPERVISOR:boolean;
    BMI1,BMI2:boolean;
    ERMSB:boolean; // Enhanced REP MOVSB/STOSB
  end;

var
  cpuFeatures:TCPUFeatures;

// =============================================================================
// Standalone functions
// =============================================================================

  // Min/Max
  function Min(a,b:integer):integer; overload; inline;
  function Min(a,b:cardinal):cardinal; overload; inline;
  function Min(a,b:int64):int64; overload; inline;
  function Min(a,b:uint64):uint64; overload; inline;
  function Min(a,b:single):single; overload; inline;
  function Min(a,b:double):double; overload; inline;
  function Min(a,b,c:integer):integer; overload;
  function Min(a,b,c:single):single; overload;
  function Max(a,b:integer):integer; overload; inline;
  function Max(a,b:cardinal):cardinal; overload; inline;
  function Max(a,b:int64):int64; overload; inline;
  function Max(a,b:uint64):uint64; overload; inline;
  function Max(a,b:single):single; overload; inline;
  function Max(a,b:double):double; overload; inline;
  function Max(a,b,c:integer):integer; overload;
  function Max(a,b,c:single):single; overload;

  // Calculate max(|a|,|b|)/min(|a|,|b|) (zero-safe)
  function Ratio(a,b:single):single;

  // Clamp
  function Clamp(v,min,max:integer):integer; overload; inline;
  function Clamp(v,min,max:single):single; overload; inline;
  function Clamp(v,min,max:double):double; overload; inline;

  // Sat - Clamp to 0..1
  function Sat(v:single):single; overload; inline;
  function Sat(v:double):double; overload; inline;

  // Lerp
  function Lerp(a,b,t:single):single; overload; inline;
  function LerpC(a,b,t:single):single; overload; inline; // clamp t
  function Lerp(a,b,t:double):double; overload; inline;

  // Wrap - wrap value into [0, max) range
  function Wrap(value,max:single):single; overload; inline;
  function Wrap(value,max:double):double; overload; inline;
  // WrapSigned - wrap value into [-period/2, period/2): the shortest signed difference
  // on a cycle, e.g. WrapSigned(a2-a1,2*Pi) for angles, WrapSigned(pos2-pos1,lapLength).
  // Cost does not depend on how many periods value spans. Any finite value lands in the
  // range, but beyond |value/period|>2^53 the result is not the exact remainder: the input
  // itself has no digits left there. Requires period>0 and a finite value/period:
  // NaN/Inf give NaN or a floating-point exception, depending on the FPU mask
  function WrapSigned(value,period:single):single; overload;
  function WrapSigned(value,period:double):double; overload;

  // Approach - move current towards target by at most maxDelta (>=0), never overshooting:
  // Approach(0,1,0.3) = 0.3, then 0.6, 0.9, 1, 1...
  function Approach(current,target,maxDelta:single):single; overload; inline;
  function Approach(current,target,maxDelta:double):double; overload; inline;

  // Rounding helpers
  function FRound(v:double):integer; inline;  // fast round, slightly biased near .5
  function PRound(v:double):integer; inline;  // symmetric nearest (away from zero on .5)
  function SRound(v:single):integer;          // stable nearest for rendering: floor(v+0.5), keeps SRound(x+1)=SRound(x)+1
  // Integer division rounded down (toward -infinity), b>0: DivFloor(-1,64)=-1, while
  // div gives 0 and shr makes a negative value huge. Not "Floor": that is Math.Floor
  function DivFloor(a,b:integer):integer; overload; inline;
  function DivFloor(a,b:int64):int64; overload; inline;

  // Swap
  procedure Swap(var a,b:integer); overload; inline;
  procedure Swap(var a,b:single); overload; inline;
  procedure Swap(var a,b:double); overload; inline;
  procedure Swap(var a,b:pointer); overload; inline;
  procedure Swap(var a,b:byte); overload; inline;
  procedure Swap(var a,b:string); overload; inline;
  procedure Swap(var a,b:string8); overload; inline;
  procedure Swap(var a,b;size:integer); overload; inline; // any size, in place; a and b must not partially overlap

  // Pow2
  function Pow2(e:integer):int64; inline;      // 2^e
  function NextPow2(v:uint64):uint64; inline; // smallest power of 2 >= v
  function Log2i(v:int64):integer;           // ceil(log2(v))

  // Conditional
  function IfThen(condition:boolean; a,b:integer):integer; overload;
  function IfThen(condition:boolean; a,b:single):single; overload;
  function IfThen(condition:boolean; a,b:string8):string8; overload;

  // --- Alignment ---  (align must be a power of 2)
  function AlignUp(val:UIntPtr; align:cardinal):UIntPtr; overload; inline;
  function AlignUp(val:pointer; align:cardinal):pointer; overload; inline;
  function AlignDown(val:UIntPtr; align:cardinal):UIntPtr; overload; inline;
  function AlignDown(val:pointer; align:cardinal):pointer; overload; inline;
  function IsAligned(val:UIntPtr; align:cardinal):boolean; overload; inline;
  function IsAligned(val:pointer; align:cardinal):boolean; overload; inline;

  // Misc
  procedure Toggle(var b:boolean); inline;
  function IsNaN(const v:single):boolean; overload; inline;
  function IsNaN(const v:double):boolean; overload; inline;

  // Check if variant has a value (not unassigned)
  function HasValue(const v:variant):boolean;

  function PtrInside(ptr,base:pointer;size:UIntPtr):boolean; inline; // check if ptr is inside memory block

  var
    // A global shared lock providing very-short-term protection against resource contention
    // via SpinLock/SpinUnlock (without parameters). Do not modify directly!
    globalSpinLock:integer=0;

  procedure SpinLock(var lock:integer); overload;
  procedure SpinLock; overload; inline; // uses globalLock
  procedure SpinUnlock(var lock:integer); overload; inline;
  procedure SpinUnlock; overload; inline; // uses globalLock

  // Stack trace support
  type
    TCallStack = array[0..3] of pointer; // 4 addresses max

    Stack = record
      // Get immediate caller address. For fast caller use: {$IFDEF FPC}get_caller_addr(get_frame){$ELSE}System.ReturnAddress{$ENDIF}
      class function Caller:pointer; static;
      // Capture call stack frames
      class function Trace(var frames:TCallStack; skip:integer=0):integer; overload; static;
      class function Trace(skip:integer=0):string8; overload; static;
    end;

// =============================================================================
// Cross-platform primitives
// =============================================================================

  function GetCurrentThreadID:TThreadIdent;
  function IsDebuggerPresent:boolean; {$IFDEF FPC} inline; {$ENDIF}
  {$IF not DECLARED(MemoryBarrier)}
  {$DEFINE NEED_MEMORY_BARRIER}
  procedure MemoryBarrier; inline;
  {$IFEND}

  // Error handling
  function GetLastErrorCode:cardinal;
  function GetLastErrorDesc:string;

// =============================================================================
// Exception classes
// =============================================================================
type
  Exception = SysUtils.Exception; // reexport

  // Base exception with stack trace support
  EBaseException=class(Exception)
  private
    FAddress:NativeUInt;
  public
    constructor Create(const msg:string); overload;
    constructor Create(const msg:string; fields:array of const); overload;
    property Address:NativeUInt read FAddress;
  end;

  // Warning: abnormal situation which doesn't prevent normal operation
  EWarning=class(EBaseException);
  // Error: program execution is violated, upper level must handle
  EError=class(EBaseException);
  // Fatal error: continuation is impossible, must terminate
  EFatalError=class(EBaseException);

  // Returns e.Message with exception address and call stack (if available).
  // Call inside the except handler while the RTL exception context is active.
  function ExceptionMsg(const e:Exception):string; overload;
  // Raise exception with "Not implemented" message
  procedure NotImplemented(msg:string=''); inline;
  procedure NotSupported(msg:string=''); inline;

  // Display a messgae using system platform facilities (stderr, MessageBox etc.). Configurable.
  procedure SystemMessage(const msg:String8);
  // Explicit debug output (to debugger console when available).
  // Unlike Log.Msg, this is intended for low-level lifecycle tracing.
  procedure DebugMsg(const msg:String8); overload;
  procedure DebugMsg(const msg:String8; const params:array of const); overload;

// === SystemMessage — configurable critical message output ===
type
  TSystemMessageFlag=(
    smLog,          // write to log via callback
    smStdErr,       // write to stderr
    smDebugOutput,  // OutputDebugString (Windows, if debugger active)
    smMessageBox,   // platform GUI message box
    smRaise);       // re-raise as EFatalError

  TSystemMessageFlags=set of TSystemMessageFlag;

var
  hasConsole:boolean; // true if program has an active console (runtime detected)
  systemMessageFlags:TSystemMessageFlags;
  // A modal box stops the calling thread until someone answers it. While unattendedCount>0
  // nobody will (in the engine: the virtual input of a window is on), SystemMessage skips
  // the outputs in unattendedOff. Clear the set to keep the boxes.
  unattendedCount:integer;
  unattendedOff:TSystemMessageFlags=[TSystemMessageFlag.smMessageBox];
  // Optional callback for logging (set by Apus.Log or application)
  onSystemMessage:procedure(const msg:String8);

// =============================================================================
// Standard storage directories
// =============================================================================
// Prefer these over hardcoded paths so bundled/sandboxed layouts (macOS .app,
// iOS containers, Android) resolve correctly. All values end with a path
// delimiter. BaseDir is set in the initialization section (it needs only the
// executable path); the writable dirs are (re)computed by SetupStorageDirs once
// the application name is known — until then they hold exe-name-based defaults.
var
  BaseDir:String8;    // read-only resource base (macOS .app Resources, else exe dir)
  LogDir:String8;     // writable location for log files
  AppDataDir:String8; // writable location for configs and saved data (persistent)
  TempDir:String8;    // writable location for temporary files
  bundleMode:boolean; // launched from inside a macOS/iOS .app (base is immutable by convention, even though the filesystem allows writing into it)

  // Fill LogDir/AppDataDir/TempDir for the given application. appName is the
  // subfolder used under the per-user data root (characters that are invalid in a
  // path are replaced); bundleId (reverse-DNS) is
  // preferred on Apple platforms when supplied. Pure computation, no filesystem
  // side effects (the writer creates the dir). Safe to call more than once.
  procedure SetupStorageDirs(const appName:String8; const bundleId:String8='');

// =============================================================================
// Env scope - the running process: executable, command line, environment
// =============================================================================
// UTF-8 on every platform and compiler. Use instead of ParamStr/ParamCount and
// SysUtils.GetEnvironmentVariable: under FPC on Windows those go through the ANSI
// code page and lose the characters it can't encode (a path with Ω or 日本).
type
  Env=record
    class function ExeName:String8; static;                  // full path of the executable
    class function ParamCount:integer; static;                // arguments, without the executable
    class function ParamStr(index:integer):String8; static;   // 1..ParamCount, '' outside; 0 - ExeName, as in RTL
    class function GetVar(const name:String8):String8; static; // environment variable, '' if not set
  end;


// =============================================================================
// Mem scope - memory operations
// =============================================================================
type
  Mem=record
    class procedure Clear(var data;size:UIntPtr); static; inline;
    class function IsZero(var data;size:UIntPtr):boolean; static;
    class procedure Fill(var data;count:UIntPtr;value:byte); static;
    class procedure FillW(var data;count:UIntPtr;value:word); static;
    class procedure FillD(var data;count:UIntPtr;value:cardinal); static;
    class procedure FillQ(var data;count:UIntPtr;value:uint64); static;
    class procedure FillF(var data;count:UIntPtr;value:single); static;
    class procedure Shift(var data;sizeInBytes,shiftOffset:integer); static; // offset>0 - shift forward
    class procedure Copy(const src; var dst;size:UIntPtr); static;
    class function Equal(const a,b;size:UIntPtr):boolean; static;
  end;

// =============================================================================
// Bits scope - bit manipulation
// =============================================================================
type
  Bits=record
    // Query flags
    class function HasAll(v,flagMask:cardinal):boolean; overload; static; inline;
    class function HasAll(v,flagMask:uint64):boolean; overload; static; inline;
    class function HasAny(v,flagMask:cardinal):boolean; overload; static; inline;
    class function HasAny(v,flagMask:uint64):boolean; overload; static; inline;
    // Set/reset flags
    class procedure SetFlag(var v:byte; flagMask:byte); overload; static; inline;
    class procedure SetFlag(var v:word; flagMask:word); overload; static; inline;
    class procedure SetFlag(var v:cardinal; flagMask:cardinal); overload; static; inline;
    class procedure SetFlag(var v:uint64; flagMask:uint64); overload; static; inline;
    class procedure Clear(var v:byte; flagMask:byte); overload; static; inline;
    class procedure Clear(var v:word; flagMask:word); overload; static; inline;
    class procedure Clear(var v:cardinal; flagMask:cardinal); overload; static; inline;
    class procedure Clear(var v:uint64; flagMask:uint64); overload; static; inline;
    // Update flags
    class procedure Modify(var v:byte; flagMask:byte; newValue:boolean); overload; static; inline;
    class procedure Modify(var v:word; flagMask:word; newValue:boolean); overload; static; inline;
    class procedure Modify(var v:cardinal; flagMask:cardinal; newValue:boolean); overload; static; inline;
    class procedure Modify(var v:uint64; flagMask:uint64; newValue:boolean); overload; static; inline;
    // Single bits
    class function Get(data:cardinal; index:integer):boolean; overload; static; inline;
    class function Get(data:uint64; index:integer):boolean; overload; static; inline;
    class procedure SetBit(var data:byte; index:integer; value:boolean=true); overload; static; inline;
    class procedure SetBit(var data:word; index:integer; value:boolean=true); overload; static; inline;
    class procedure SetBit(var data:cardinal; index:integer; value:boolean=true); overload; static; inline;
    class procedure SetBit(var data:uint64; index:integer; value:boolean=true); overload; static; inline;
    // Bit fields (multi-bit): index - 0-based field position, size - field size in bits (<32)
    class function GetBits(data:cardinal; index,size:integer):cardinal; overload; static;
    class function GetBits(data:uint64; index,size:integer):uint64; overload; static;
    class procedure SetBits(var data:byte; index,size,value:integer); overload; static;
    class procedure SetBits(var data:word; index,size,value:integer); overload; static;
    class procedure SetBits(var data:cardinal; index,size,value:integer); overload; static;
    class procedure SetBits(var data:uint64; index,size,value:integer); overload; static;
    // Pack bytes into larger integer types
    class function Pack(b0,b1:byte):word; overload; static; inline;
    class function Pack(b0,b1,b2,b3:byte):cardinal; overload; static; inline;
    class function Pack(b0,b1,b2,b3,b4,b5,b6,b7:byte):UInt64; overload; static; inline;
    // Pack words into larger integer types (PackW to avoid clash with 4-byte Pack)
    class function PackW(w0,w1:word):cardinal; overload; static; inline;
    class function PackW(w0,w1,w2,w3:word):UInt64; overload; static; inline;
    // Extract byte/word by index from packed integer
    class function GetByte(data:cardinal;index:integer):byte; overload; static; inline;
    class function GetByte(data:UInt64;index:integer):byte; overload; static; inline;
    class function GetWord(data:cardinal;index:integer):word; overload; static; inline;
    class function GetWord(data:UInt64;index:integer):word; overload; static; inline;
    // Swap two 16-bit halves of a 32-bit value
    class function SwapWords(v:cardinal):cardinal; static; inline;
  end;

// =============================================================================
// Sort scope - low-level record sorting helpers
// =============================================================================
type
  Sort=record
    // Sort array of records by field at byte offset
    class procedure ByInt(var items;itemSize,itemCount,offset:integer;asc:boolean=true); static;
    class procedure ByFloat(var items;itemSize,itemCount,offset:integer;asc:boolean=true); static;
    class procedure ByDouble(var items;itemSize,itemCount,offset:integer;asc:boolean=true); static;
    class procedure ByStr(var items;itemSize,itemCount,offset:integer;asc:boolean=true); static; // String8 field
  end;

// =============================================================================
// Time scope - high-precision time functions
// =============================================================================
type
  Time=record
    class function Now:TDateTime; static;  // local time (high-precision)
    class function UTC:TDateTime; static;  // UTC time (high-precision)
    class function Stamp:string8; static;   // HH:MM:SS.mmm for logs
    // Monotonic milliseconds since program start, based on the high-resolution platform clock.
    // The value has 1ms granularity and is suitable for frame/input timing and timeout logic.
    class function Ticks:int64; static;
    // High-precision monotonic microseconds since program start (QPC/clock_gettime based).
    class function TicksUs:int64; static;
    // High-precision monotonic seconds since program start (QPC/clock_gettime based).
    class function TicksSec:double; static;
    // Sleep for specified milliseconds
    class procedure Sleep(ms:integer); static;
    {$IFDEF TIME_OVERRIDE}
    // Test-only manual override for monotonic time (microseconds since program start).
    // 0 means "override disabled".
    class procedure Override(timeUs:int64); static;
    {$ENDIF}
  end;
  CoreTime = Time; // Alias to avoid name clash with SysUtils.Time etc.

// =============================================================================
// Atomic scope - atomic operations for lock-free synchronization
// =============================================================================
type
  // Memory order: every read-modify-write operation (Inc..CmpExchange) is a full barrier.
  // Load is an acquire: later reads and writes are not moved before it. Store is a release:
  // earlier reads and writes are not moved after it. Load/Store are not inline on purpose:
  // the call is also a compiler barrier, so a wait loop reads the variable every time.
  // Targets must be naturally aligned (no packed records).
  // Pointer overloads take a pointer variable: cast typed ones, Atomic.Load(pointer(obj))
  Atomic=record
    // Inc/Dec/Add/Sub return the new value
    class function Inc(var target:longint):longint; static; inline;
    class function Dec(var target:longint):longint; static; inline;
    class function Add(var target:longint; value:longint):longint; static; inline;
    class function Sub(var target:longint; value:longint):longint; static; inline;
    // Exchange returns the old value; CmpExchange writes newValue only if target=comparand
    // and returns the value target had before (=comparand on success)
    class function Exchange(var target:longint; value:longint):longint; overload; static; inline;
    class function Exchange(var target:pointer; value:pointer):pointer; overload; static; inline;
    class function CmpExchange(var target:longint; newValue,comparand:longint):longint; overload; static; inline;
    class function CmpExchange(var target:pointer; newValue,comparand:pointer):pointer; overload; static; inline;
    // Load (acquire) / Store (release)
    class function Load(var target:longint):longint; overload; static;
    class function Load(var target:pointer):pointer; overload; static;
    class procedure Store(var target:longint; value:longint); overload; static;
    class procedure Store(var target:pointer; value:pointer); overload; static;
    // Full barrier: no read or write crosses it in either direction
    class procedure Fence; static;
  end;

// =============================================================================
// Timer scope - high-resolution interval measurement (QPC / clock_gettime)
// =============================================================================
type
  Timer=record
    // Explicit timer: capture start into caller's variable, then read elapsed
    class procedure Start(out t:int64); overload; static; inline;
    class function Get(const t:int64):double; overload; static; // returns seconds
    // Internal (global) timer: Start/Get without parameter
    class procedure Start; overload; static;
    class function Get:double; overload; static;
  end;

// =============================================================================
// TStepClock - fixed-step clock: turns elapsed time into whole simulation steps of 1/rate s
// and the fraction of the next one (to interpolate the drawn state). Exact in integers: the
// step length is never rounded, so the same total time gives the same steps however it is
// split into frames. Runs nothing itself:
//   clock.Init(960);
//   for i:=1 to clock.Tick do sim.Step(clock.StepTime);
//   view.Paint(clock.Alpha);
// =============================================================================
type
  TStepClock=record
    rate:integer;        // steps per second
    maxElapsedUs:int64;  // a longer frame (stall, debugger, resume) is cut to this; 0 - no limit.
                         // It also bounds the steps per frame: a slow simulation never spirals
    total:int64;         // steps since Init: the simulation time is total/rate
    procedure Init(stepsPerSecond:integer;aMaxElapsedUs:int64=100000);
    // Drop the accumulated fraction and the time stamp of Tick (after a pause or a load)
    procedure Reset;
    // Account elapsed time, return the number of steps to run now. Negative counts as 0
    function Advance(elapsedUs:int64):integer;
    // Advance by the time since the previous Tick or Reset (Time.TicksUs); the first one gives 0
    function Tick:integer;
    function Alpha:double;    // fraction of the next step done, [0,1)
    function StepTime:double; // 1/rate s, the dt of one step
  private
    remainder:int64;          // accumulated microseconds*rate below one step: [0,1e6)
    lastUs:int64;             // time stamp of the previous Tick
    started:boolean;          // lastUs is valid
  end;

// =============================================================================
// TRandom - fast pseudo-random generator with explicit state (PCG32, not cryptographic).
// An instance is not thread-safe: use one per thread or guard it with a lock.
// =============================================================================
type
  TRandom=record
    // Reproducible sequence; different streams give unrelated sequences for the same seed
    procedure Init(seed:uint64;stream:uint64=0);
    // Differs per process, thread and call: clock, PID, thread ID, stack address, call counter
    procedure InitUnique;
    function Next:cardinal;               // raw 32 bits
    function Int(max:cardinal):cardinal;  // uniform in [0..max-1]
    function Range(min,max:integer):integer; // uniform in [min..max]
    function Float:single;                // uniform in [0..1)
    function Chance(p:single):boolean;    // true with probability p
    function Round(v:single):integer;     // floor or ceil, ceil with probability frac(v)
    function Sum(n:integer=1):single;     // n times (Float-Float); n=6 approximates Normal
    function Normal:single;               // gaussian: mean 0, sigma 1
    function Exp(mean:single=1.0):single; // exponential with the given mean
  private
    state,add:uint64;
    spare:single; // second Box-Muller value
    hasSpare:boolean;
  end;

implementation

uses
  Apus.Conv, DateUtils, Variants
  // RTL string conversions (UTF8String <-> UnicodeString, literals in expressions) on desktop
  // Unix as on Windows: without cwstring non-ASCII text turns into '?'. The engine itself
  // does not need it (String8 + own UTF-8 code); -dNOCWSTRING builds without it to check that
  {$IF defined(UNIX) and not defined(ANDROID) and not defined(IOS) and not defined(NOCWSTRING)}, cwstring{$IFEND}
  {$IFDEF MSWINDOWS}, Windows{$ENDIF}
  {$IFDEF UNIX}, BaseUnix{$ENDIF}
  {$IF DEFINED(LINUX) OR DEFINED(ANDROID)}, Linux{$IFEND};

{$IFDEF UNIX}
const APUS_CLOCK_MONOTONIC={$IFDEF DARWIN}6{$ELSE}CLOCK_MONOTONIC{$ENDIF};
{$ENDIF}
{$IFDEF DARWIN}
function clock_gettime(clockID:longint; timeSpec:PTimeSpec):longint; cdecl; external 'c';
{$ENDIF}

{$IFDEF MSWINDOWS}
function RtlCaptureStackBackTrace(
  FramesToSkip: Cardinal;
  FramesToCapture: Cardinal;
  BackTrace: Pointer;
  BackTraceHash: PCardinal
): Word; stdcall; external 'kernel32.dll' name 'RtlCaptureStackBackTrace';
{$ENDIF}


// =============================================================================
// Stack scope - stack trace utilities
// =============================================================================

class function Stack.Caller:pointer;
{$IFDEF MSWINDOWS}
begin
  // skip 2 frames: Caller itself + immediate caller
  if RtlCaptureStackBackTrace(2,1,@result,nil)=0 then
    result:=nil;
end;
{$ELSE}
begin
  // skip 2 frames: Caller itself + immediate caller
  result:=get_caller_addr(get_caller_frame(get_frame));
end;
{$ENDIF}

class function Stack.Trace(var frames:TCallStack; skip:integer):integer;
{$IFDEF MSWINDOWS}
begin
  result:=RtlCaptureStackBackTrace(skip,Length(frames),@frames[0],nil);
end;
{$ELSE}
var
  frame:pointer;
  i:integer;
begin
  result:=0;
  frame:=get_frame;
  // skip requested frames
  for i:=0 to skip do
    if frame<>nil then frame:=get_caller_frame(frame);
  // capture stack
  for i:=0 to High(frames) do begin
    if frame=nil then break;
    frames[i]:=get_caller_addr(frame);
    inc(result);
    frame:=get_caller_frame(frame);
  end;
end;
{$ENDIF}

class function Stack.Trace(skip:integer=0):string8;
var
  frames:TCallStack;
  count,i:integer;
begin
  // capture call stack (skip=1 to skip constructor itself)
  count:=Stack.Trace(frames,1);
  if count<=0 then exit;
  result:='[';
  for i:=0 to count-1 do begin
    result:=result+Conv.ToStr(frames[i]);
    if i<count-1 then result:=result+'->';
  end;
  result:=result+'] ';
end;

class function Atomic.Exchange(var target:longint; value:longint):longint;
begin
 {$IF Declared(AtomicExchange)}
 result:=AtomicExchange(target,value);
 {$ELSE}
 result:=InterlockedExchange(target,value);
 {$ENDIF}
end;

class function Atomic.Exchange(var target:pointer; value:pointer):pointer;
begin
 {$IF Declared(AtomicExchange)}
 result:=AtomicExchange(target,value);
 {$ELSE}
 result:=System.InterlockedExchange(target,value); // the Windows unit hides the pointer overload
 {$ENDIF}
end;

class function Atomic.CmpExchange(var target:longint; newValue,comparand:longint):longint;
begin
 {$IF Declared(AtomicCmpExchange)}
 result:=AtomicCmpExchange(target,newValue,comparand);
 {$ELSE}
 result:=InterlockedCompareExchange(target,newValue,comparand);
 {$ENDIF}
end;

class function Atomic.CmpExchange(var target:pointer; newValue,comparand:pointer):pointer;
begin
 {$IF Declared(AtomicCmpExchange)}
 result:=AtomicCmpExchange(target,newValue,comparand);
 {$ELSE}
 result:=System.InterlockedCompareExchange(target,newValue,comparand); // the Windows unit hides the pointer overload
 {$ENDIF}
end;

// x86 keeps loads in order with other loads and stores, and stores with earlier loads and
// stores: a plain aligned mov is already an acquire load and a release store. Weak memory
// models (ARM) need a barrier after the load and before the store
class function Atomic.Load(var target:longint):longint;
begin
 result:=target;
 {$IF not (DEFINED(CPUX86) OR DEFINED(CPUX64))}
 Fence;
 {$IFEND}
end;

class function Atomic.Load(var target:pointer):pointer;
begin
 result:=target;
 {$IF not (DEFINED(CPUX86) OR DEFINED(CPUX64))}
 Fence;
 {$IFEND}
end;

class procedure Atomic.Store(var target:longint; value:longint);
begin
 {$IF not (DEFINED(CPUX86) OR DEFINED(CPUX64))}
 Fence;
 {$IFEND}
 target:=value;
end;

class procedure Atomic.Store(var target:pointer; value:pointer);
begin
 {$IF not (DEFINED(CPUX86) OR DEFINED(CPUX64))}
 Fence;
 {$IFEND}
 target:=value;
end;

class procedure Atomic.Fence;
begin
 {$IFDEF FPC}
 ReadWriteBarrier;
 {$ELSE}
 MemoryBarrier;
 {$ENDIF}
end;

// The wait strategy differs per platform on purpose, both are chosen by measurement
// (2026-10-23, Xeon E5-2660 v4, 1..48 threads, sections of ~0 and ~100ns, 0..1us of work
// outside the lock; throughput, ns per operation):
// - Windows: Sleep(0) costs ~0.3us. Yielding at once is the best or equal in every case,
//   any spinning before it (16..256 rounds, TTAS+pause) is slower up to 2-3x.
// - Linux: Sleep(0) is nanosleep and costs ~88us. Yielding at once still wins at extreme
//   contention, but with real work outside the lock it is 1.3-1.6x slower than 16 rounds
//   of spinning first, and every collision stalls the thread for 88us. sched_yield instead
//   of Sleep(0) after the spin is 3-5x slower at high contention.
// macOS was not measured, it follows the Linux path (nanosleep as well).
{$IFNDEF MSWINDOWS}
const
  SPIN_ROUNDS=16;

procedure CpuPause; inline;
begin
  {$IF DEFINED(FPC) AND (DEFINED(CPUX86) OR DEFINED(CPUX64))}
  asm pause end;
  {$IFEND}
end;
{$ENDIF}

procedure SpinLock(var lock:integer);
{$IFDEF MSWINDOWS}
begin
  while Atomic.CmpExchange(lock,1,0)<>0 do Time.Sleep(0);
end;
{$ELSE}
var
  i:integer;
begin
  repeat
    if (lock=0) and (Atomic.CmpExchange(lock,1,0)=0) then exit;
    // spin on a plain read (no cache line ping-pong), sleep only if the lock stays busy
    i:=0;
    while (lock<>0) and (i<SPIN_ROUNDS) do begin
      CpuPause;
      inc(i);
    end;
    if lock<>0 then Time.Sleep(0);
  until false;
end;
{$ENDIF}

procedure SpinLock; inline;
begin
  SpinLock(globalSpinLock);
end;

procedure SpinUnlock(var lock:integer); inline;
begin
  {$IF DEFINED(CPUX86) OR DEFINED(CPUX64)}
  lock:=0; // x86 does not reorder stores with earlier loads/stores: a plain store releases the lock
  {$ELSE}
  Atomic.Store(lock,0); // weak memory model (ARM): release
  {$IFEND}
end;

procedure SpinUnlock; inline;
begin
  SpinUnlock(globalSpinLock);
end;

// =============================================================================
// Cross-platform primitives implementation
// =============================================================================

function GetCurrentThreadID:TThreadIdent;
begin
{$IFDEF MSWINDOWS}
  result:=windows.GetCurrentThreadId;
{$ELSE}
  result:=TThreadIdent(system.GetCurrentThreadID); // pthread_t is a pointer on Darwin/BSD, PtrUInt on Linux
{$ENDIF}
end;

{ Atomic }

class function Atomic.Inc(var target:longint):longint;
begin
 {$IF Declared(AtomicIncrement)}
 result:=AtomicIncrement(target);
 {$ELSE}
 result:=InterlockedIncrement(target);
 {$ENDIF}
end;

class function Atomic.Dec(var target:longint):longint;
begin
 {$IF Declared(AtomicDecrement)}
 result:=AtomicDecrement(target);
 {$ELSE}
 result:=InterlockedDecrement(target);
 {$ENDIF}
end;

// one locked xadd; Delphi's AtomicIncrement returns the new value, FPC's
// InterlockedExchangeAdd the old one
class function Atomic.Add(var target:longint; value:longint):longint;
begin
 {$IF Declared(AtomicIncrement)}
 result:=AtomicIncrement(target,value);
 {$ELSE}
 result:=InterlockedExchangeAdd(target,value)+value;
 {$ENDIF}
end;

class function Atomic.Sub(var target:longint; value:longint):longint;
begin
 result:=Add(target,-value);
end;

// Probing with ptrace(PTRACE_TRACEME) is not an option: it makes the parent process the
// tracer for good (PTRACE_DETACH from the tracee does nothing), so a later probe sees a
// "debugger", and every signal stops the process until the parent lets it go
{$IF DEFINED(LINUX) OR DEFINED(ANDROID)}
// TracerPid in /proc/self/status: 0 - not traced
function DetectDebugger:boolean;
var
  h:longint;
  buf:array[0..4095] of AnsiChar;
  n,i:integer;
  st:AnsiString;
begin
  result:=false;
  h:=FpOpen('/proc/self/status',O_RDONLY);
  if h<0 then exit;
  n:=FpRead(h,buf,sizeof(buf));
  FpClose(h);
  if n<=0 then exit;
  SetString(st,PAnsiChar(@buf[0]),n);
  i:=Pos('TracerPid:',st);
  if i=0 then exit;
  inc(i,length('TracerPid:'));
  while (i<=length(st)) and (st[i] in [' ',#9]) do inc(i);
  result:=(i<=length(st)) and (st[i] in ['1'..'9']);
end;
{$ELSEIF DEFINED(DARWIN) AND NOT DEFINED(IOS)}
const
  CTL_KERN=1;
  KERN_PROC=14;
  KERN_PROC_PID=1;
  P_TRACED=$800;
  KP_PROC_FLAG_OFS=32; // kinfo_proc.kp_proc.p_flag, 64-bit layout
function sysctl(name:PInteger;nameLen:cardinal;oldP:pointer;oldLenP:PSizeUInt;
  newP:pointer;newLen:SizeUInt):integer; cdecl; external 'c' name 'sysctl';

// P_TRACED flag of the process (Apple QA1361)
function DetectDebugger:boolean;
var
  mib:array[0..3] of integer;
  info:array[0..1023] of byte; // kinfo_proc is 648 bytes
  size:SizeUInt;
begin
  mib[0]:=CTL_KERN; mib[1]:=KERN_PROC; mib[2]:=KERN_PROC_PID; mib[3]:=FpGetpid;
  FillChar(info,sizeof(info),0);
  size:=sizeof(info);
  result:=(sysctl(@mib[0],4,@info[0],@size,nil,0)=0) and (size>=KP_PROC_FLAG_OFS+4) and
    (PInteger(@info[KP_PROC_FLAG_OFS])^ and P_TRACED<>0);
end;
{$IFEND}

var
  debuggerPresentCache:shortint=-1; // -1 unknown, 0 no debugger, 1 debugger detected

function IsDebuggerPresent:boolean;
begin
{$IFDEF MSWINDOWS}
  if debuggerPresentCache<0 then
    debuggerPresentCache:=byte(windows.IsDebuggerPresent);
  result:=debuggerPresentCache<>0;
{$ELSE}
  {$IF DEFINED(LINUX) OR DEFINED(ANDROID) OR (DEFINED(DARWIN) AND NOT DEFINED(IOS))}
  if debuggerPresentCache<0 then
    debuggerPresentCache:=byte(DetectDebugger);
  result:=debuggerPresentCache<>0;
  {$ELSE}
  result:=false;
  {$IFEND}
{$ENDIF}
end;

procedure DebugMsg(const msg:String8);
begin
{$IFDEF MSWINDOWS}
  if IsDebuggerPresent then
    OutputDebugStringA(PAnsiChar(msg));
{$ELSE}
  if IsDebuggerPresent and hasConsole then
    WriteLn({$IFDEF FPC}StdErr{$ELSE}ErrOutput{$ENDIF},msg);
{$ENDIF}
end;

procedure DebugMsg(const msg:String8; const params:array of const);
begin
  DebugMsg(String8(Format(string(msg),params)));
end;

{$IFDEF NEED_MEMORY_BARRIER}
procedure MemoryBarrier; inline;
begin
  Atomic.Fence;
end;
{$ENDIF}

var
  timerMul:double; // seconds per high-resolution timer tick
  timerMulMs:double; // milliseconds per high-resolution timer tick
  timerMulUs:double; // microseconds per high-resolution timer tick
  internalTimer:int64;
  qpcBase:int64; // subtracted from QPC/monotonic value to make values relative to program start
  {$IFDEF TIME_OVERRIDE}
  timeOverrideUs:int64=0;
  {$ENDIF}

procedure QPC(out value:int64); inline;
{$IFDEF MSWINDOWS}
begin
  windows.QueryPerformanceCounter(value);
end;
{$ELSE}
var
  tp:TTimeSpec;
begin
  clock_gettime(APUS_CLOCK_MONOTONIC,@tp);
  value:=int64(tp.tv_sec)*1000000+tp.tv_nsec div 1000;
end;
{$ENDIF}

{ Timer }

class procedure Timer.Start(out t:int64);
begin
  QPC(t);
end;

class function Timer.Get(const t:int64):double;
var
  now:int64;
begin
  QPC(now);
  result:=(now-t)*timerMul;
end;

class procedure Timer.Start;
begin
  QPC(internalTimer);
end;

class function Timer.Get:double;
var
  now:int64;
begin
  QPC(now);
  result:=(now-internalTimer)*timerMul;
end;

{ TStepClock }

procedure TStepClock.Init(stepsPerSecond:integer;aMaxElapsedUs:int64=100000);
begin
  ASSERT(stepsPerSecond>0);
  ASSERT(aMaxElapsedUs>=0);
  rate:=stepsPerSecond;
  maxElapsedUs:=aMaxElapsedUs;
  total:=0;
  Reset;
end;

procedure TStepClock.Reset;
begin
  remainder:=0;
  started:=false;
end;

function TStepClock.Advance(elapsedUs:int64):integer;
var
  steps:int64;
begin
  ASSERT(rate>0,'TStepClock: Init was not called');
  if elapsedUs<=0 then exit(0);
  if (maxElapsedUs>0) and (elapsedUs>maxElapsedUs) then elapsedUs:=maxElapsedUs;
  // one step is 1e6 units of microseconds*rate: exact for any rate
  remainder:=remainder+elapsedUs*rate;
  steps:=remainder div 1000000;
  remainder:=remainder-steps*1000000;
  inc(total,steps);
  result:=steps;
end;

function TStepClock.Tick:integer;
var
  now:int64;
begin
  now:=Time.TicksUs;
  if started then result:=Advance(now-lastUs)
   else result:=0;
  lastUs:=now;
  started:=true;
end;

function TStepClock.Alpha:double;
begin
  result:=remainder/1000000;
end;

function TStepClock.StepTime:double;
begin
  result:=1/rate;
end;

{ TRandom }

var
  randomInitCounter:longint; // makes InitUnique calls within one clock tick differ

const
  PCG_MULT=uint64(6364136223846793005);
  GOLDEN64=uint64($9E3779B97F4A7C15);

// PCG32 reference seeding (pcg32_srandom_r)
procedure TRandom.Init(seed:uint64;stream:uint64);
begin
  state:=0;
  add:=(stream shl 1) or 1; // the increment must be odd
  Next;
  state:=state+seed;
  Next;
  hasSpare:=false;
end;

procedure TRandom.InitUnique;
var
  utc:double;
  seed,stream,pid:uint64;
begin
  utc:=Time.UTC;
  move(utc,seed,8);
  seed:=seed xor uint64(Time.TicksUs)*GOLDEN64;
  seed:=seed xor uint64(UIntPtr(@utc)); // stack address (ASLR)
  seed:=seed+uint64(Atomic.Inc(randomInitCounter))*GOLDEN64;
  {$IFDEF MSWINDOWS}
  pid:=GetCurrentProcessId;
  {$ELSE}{$IFDEF UNIX}
  pid:=fpGetPid;
  {$ELSE}
  pid:=0;
  {$ENDIF}{$ENDIF}
  stream:=(pid shl 32) xor uint64(GetCurrentThreadID);
  Init(seed,stream);
end;

// PCG32 XSH-RR: LCG step, the output is a permutation of the old state
function TRandom.Next:cardinal;
var
  old:uint64;
  xorShifted,rot:cardinal;
begin
  old:=state;
  state:=old*PCG_MULT+add;
  xorShifted:=cardinal(((old shr 18) xor old) shr 27);
  rot:=cardinal(old shr 59);
  result:=(xorShifted shr rot) or (xorShifted shl ((32-rot) and 31));
end;

function TRandom.Int(max:cardinal):cardinal;
begin
  ASSERT(max>0);
  result:=cardinal((uint64(Next)*max) shr 32); // multiply-shift: bias below max/2^32
end;

function TRandom.Range(min,max:integer):integer;
var
  span:int64;
begin
  ASSERT(max>=min);
  span:=int64(max)-min+1;
  if span>High(cardinal) then exit(integer(Next)); // the whole integer range
  result:=integer(min+int64(Int(cardinal(span))));
end;

function TRandom.Float:single;
const
  scale:single=1/16777216; // 2^-24
begin
  result:=(Next shr 8)*scale; // 24 bits fit the mantissa exactly, so never 1.0
end;

function TRandom.Chance(p:single):boolean;
begin
  result:=Float<p;
end;

function TRandom.Round(v:single):integer;
begin
  result:=Trunc(v);
  if v<result then dec(result); // floor for negative values
  if Float<v-result then inc(result);
end;

function TRandom.Sum(n:integer):single;
var
  i:integer;
begin
  result:=0;
  for i:=1 to n do
    result:=result+Float-Float;
end;

// Box-Muller transform: one pair of uniform values gives two independent gaussian values
function TRandom.Normal:single;
var
  r,a:double;
begin
  if hasSpare then begin
    hasSpare:=false;
    exit(spare);
  end;
  r:=Sqrt(-2*Ln(1-Float)); // 1-Float is in (0..1]
  a:=2*Pi*Float;
  spare:=r*Sin(a);
  hasSpare:=true;
  result:=r*Cos(a);
end;

function TRandom.Exp(mean:single):single;
begin
  result:=-mean*Ln(1-Float);
end;


function GetLastErrorCode:cardinal;
begin
{$IF declared(GetLastError)}
  result:=GetLastError;
{$ELSE}
  {$IF Declared(fpGetErrno)}
  result:=fpGetErrno;
  {$ELSE}
  result:=0;
  {$ENDIF}
{$ENDIF}
end;

function GetLastErrorDesc:string;
var
  code:cardinal;
begin
  code:=GetLastErrorCode;
{$IF Declared(SysErrorMessage)}
  result:=SysErrorMessage(code)+Format(' (%d)',[code]);
{$ELSE}
  if code=0 then result:='NO ERROR'
   else result:=Format('CODE %d (%8x)',[code,code]);
{$ENDIF}
end;

// =============================================================================
// Standalone functions implementation
// =============================================================================

function IntArrayHelper.IndexOf(value:integer):integer;
var
  i:integer;
begin
  for i:=0 to high(Self) do
    if Self[i]=value then begin
      result:=i;
      exit;
    end;
  result:=-1;
end;

function IntArrayHelper.Contains(value:integer):boolean;
begin
  result:=IndexOf(value)>=0;
end;

procedure IntArrayHelper.Add(value:integer);
begin
  Self:=Self+[value];
end;

function IntArrayHelper.Remove(value:integer):boolean;
var
  i,n:integer;
begin
  i:=IndexOf(value);
  if i<0 then begin
    result:=false;
    exit;
  end;
  n:=length(Self);
  if i<n-1 then
    Move(Self[i+1],Self[i],(n-i-1)*sizeOf(Self[0]));
  setLength(Self,n-1);
  result:=true;
end;

function Min(a,b:integer):integer;
begin
  if a<b then result:=a else result:=b;
end;

function Min(a,b:cardinal):cardinal;
begin
  if a<b then result:=a else result:=b;
end;

function Min(a,b:int64):int64;
begin
  if a<b then result:=a else result:=b;
end;

function Min(a,b:uint64):uint64;
begin
  if a<b then result:=a else result:=b;
end;

function Min(a,b:single):single;
begin
  if a<b then result:=a else result:=b;
end;

function Min(a,b:double):double;
begin
  if a<b then result:=a else result:=b;
end;

function Min(a,b,c:integer):integer;
begin
  result:=a;
  if b<result then result:=b;
  if c<result then result:=c;
end;

function Min(a,b,c:single):single;
begin
  result:=a;
  if b<result then result:=b;
  if c<result then result:=c;
end;

function Max(a,b:integer):integer;
begin
  if a>b then result:=a else result:=b;
end;

function Max(a,b:cardinal):cardinal;
begin
  if a>b then result:=a else result:=b;
end;

function Max(a,b:int64):int64;
begin
  if a>b then result:=a else result:=b;
end;

function Max(a,b:uint64):uint64;
begin
  if a>b then result:=a else result:=b;
end;

function Max(a,b:single):single;
begin
  if a>b then result:=a else result:=b;
end;

function Max(a,b:double):double;
begin
  if a>b then result:=a else result:=b;
end;

function Max(a,b,c:integer):integer;
begin
  result:=a;
  if b>result then result:=b;
  if c>result then result:=c;
end;

function Max(a,b,c:single):single;
begin
  result:=a;
  if b>result then result:=b;
  if c>result then result:=c;
end;

procedure Swap(var a,b:single);
var
  c:single;
begin
  c:=a; a:=b; b:=c;
end;

function Ratio(a,b:single):single;
begin
  if a<0 then a:=-a;
  if b<0 then b:=-b;
  if a<b then Swap(a,b);
  if b=0 then exit(MAX_FLOAT);
  result:=a/b;
end;

function Clamp(v,min,max:integer):integer;
begin
  result:=v;
  if v>max then result:=max;
  if v<min then result:=min;
end;

function Clamp(v,min,max:single):single;
begin
  result:=v;
  if v>max then result:=max;
  if v<min then result:=min;
end;

function Clamp(v,min,max:double):double;
begin
  result:=v;
  if v>max then result:=max;
  if v<min then result:=min;
end;

function Sat(v:single):single;
begin
  result:=v;
  if v>1.0 then result:=1.0;
  if v<0.0 then result:=0.0;
end;

function Sat(v:double):double;
begin
  result:=v;
  if v>1.0 then result:=1.0;
  if v<0.0 then result:=0.0;
end;

function Lerp(a,b,t:single):single;
begin
  result:=a+(b-a)*t;
end;

function LerpC(a,b,t:single):single;
begin
  if t<0 then t:=0;
  if t>1 then t:=1;
  result:=a+(b-a)*t;
end;

function Lerp(a,b,t:double):double;
begin
  result:=a+(b-a)*t;
end;

function Wrap(value,max:single):single;
begin
  if (value>=0) and (value<max) then exit(value); // fast path: already in range
  result:=frac(value/max)*max;
  if result<0 then result:=result+max;
end;

function Wrap(value,max:double):double;
begin
  if (value>=0) and (value<max) then exit(value); // fast path: already in range
  result:=frac(value/max)*max;
  if result<0 then result:=result+max;
end;

function WrapSigned(value,period:single):single;
var
  v,p:double;
begin
  v:=value; p:=period; // computed in double, rounded to single once
  result:=WrapSigned(v,p);
  if result>=period*0.5 then result:=result-period; // rounding to single may hit +period/2
end;

function WrapSigned(value,period:double):double;
var
  half,n,k:double;
  pass:integer;
begin
  ASSERT(period>0);
  half:=period*0.5;
  result:=value;
  // One pass while |value/period|<2^53. Above that period*k is rounded and the remainder
  // is about ulp(value): the next pass reduces it again, each pass shrinks a huge value by
  // ~2^-53, so even 1E308 needs ~20 passes. The bound stops NaN/Inf, which never get in range
  for pass:=1 to 64 do begin
    if (result>=-half) and (result<half) then exit; // in range
    // k = floor(result/period+0.5) as a float: no integer overflow for huge values
    n:=result/period+0.5;
    k:=Int(n);
    if k>n then k:=k-1;
    result:=result-period*k;
    // rounding of the product may leave result just outside the range
    if result>=half then result:=result-period
    else
    if result<-half then result:=result+period;
  end;
end;

function Approach(current,target,maxDelta:single):single;
begin
  ASSERT(maxDelta>=0);
  if target>current+maxDelta then result:=current+maxDelta
  else
  if target<current-maxDelta then result:=current-maxDelta
  else
    result:=target;
end;

function Approach(current,target,maxDelta:double):double;
begin
  ASSERT(maxDelta>=0);
  if target>current+maxDelta then result:=current+maxDelta
  else
  if target<current-maxDelta then result:=current-maxDelta
  else
    result:=target;
end;

function FRound(v:double):integer;
const
  EPSILON=0.00001;
begin
  result:=round(v+EPSILON);
end;

function DivFloor(a,b:integer):integer;
begin
  ASSERT(b>0);
  result:=a div b;
  if (a<0) and (result*b<>a) then dec(result);
end;

function DivFloor(a,b:int64):int64;
begin
  ASSERT(b>0);
  result:=a div b;
  if (a<0) and (result*b<>a) then dec(result);
end;

function PRound(v:double):integer;
begin
  if v>0 then result:=trunc(v+0.5)
   else result:=trunc(v-0.5);
end;

function SRound(v:single):integer;
{$IFDEF CPUX86ASM}
const
  const_0_5:single=0.5;
asm
  {$IFDEF CPUx64}
  addss xmm0,[const_0_5+rip]
  roundss xmm0,xmm0,1
  cvtss2si rax,xmm0
  {$ELSE}
  movss xmm0,v
  addss xmm0,const_0_5
  roundss xmm0,xmm0,1
  cvtss2si eax,xmm0
  {$ENDIF}
end;
{$ELSE}
begin
  // Keep behavior identical to SSE path: floor(v+0.5), not trunc(v+0.5).
  // This preserves translation invariance: SRound(x+1)=SRound(x)+1.
  v:=v+0.5;
  result:=trunc(v);
  if result>v then dec(result);
end;
{$ENDIF}

procedure Swap(var a,b:integer);
var
  c:integer;
begin
  c:=a; a:=b; b:=c;
end;

procedure Swap(var a,b:double);
var
  c:double;
begin
  c:=a; a:=b; b:=c;
end;

procedure Swap(var a,b:pointer);
var
  c:pointer;
begin
  c:=a; a:=b; b:=c;
end;

procedure Swap(var a,b:byte);
var
  c:byte;
begin
  c:=a; a:=b; b:=c;
end;

procedure Swap(var a,b:string);
var
  c:string;
begin
  c:=a; a:=b; b:=c;
end;

procedure Swap(var a,b:string8);
var
  c:string8;
begin
  c:=a; a:=b; b:=c;
end;

procedure Swap(var a,b;size:integer);
var
  pa,pb:PNativeUInt;
  t:NativeUInt;
  ba,bb:PByte;
  tb:byte;
begin
  // exchange in place by machine words: no buffer, so no size limit.
  // NativeUInt rather than uint64: unaligned 64-bit access may fault on ARM32
  pa:=@a; pb:=@b;
  while size>=SizeOf(NativeUInt) do begin
    t:=pa^; pa^:=pb^; pb^:=t;
    inc(pa); inc(pb);
    dec(size,SizeOf(NativeUInt));
  end;
  ba:=PByte(pa); bb:=PByte(pb);
  while size>0 do begin // tail shorter than a word
    tb:=ba^; ba^:=bb^; bb^:=tb;
    inc(ba); inc(bb);
    dec(size);
  end;
end;

function NextPow2(v:uint64):uint64;
begin
  if v<=1 then begin
    result:=1;
    exit;
  end;
  // Round up to next power of two (64-bit). Overflow returns 0.
  dec(v);
  v:=v or (v shr 1);
  v:=v or (v shr 2);
  v:=v or (v shr 4);
  v:=v or (v shr 8);
  v:=v or (v shr 16);
  v:=v or (v shr 32);
  result:=v+1;
end;

function Pow2(e:integer):int64;
begin
  result:=0;
  // int64 signed range: 2^63 is not representable as positive value
  if (e>=0) and (e<63) then
    result:=int64(1) shl e;
end;

function Log2i(v:int64):integer;
var
  u:uint64;
begin
  if v<=1 then Exit(0);
  u:=uint64(v-1);
  result:=0;
  while u>0 do begin
    inc(result);
    u:=u shr 1;
  end;
end;

function IfThen(condition:boolean; a,b:integer):integer;
begin
  if condition then result:=a else result:=b;
end;
function IfThen(condition:boolean; a,b:single):single;
begin
  if condition then result:=a else result:=b;
end;
function IfThen(condition:boolean; a,b:string8):string8;
begin
  if condition then result:=a else result:=b;
end;

procedure Toggle(var b:boolean);
begin
  b:=not b;
end;

function IsNaN(const v:single):boolean;
var
  bits:cardinal;
begin
  // bit check to avoid FPU exception in FPC
  Move(v,bits,4);
  result:=(bits and $7F800000=$7F800000) and (bits and $007FFFFF<>0);
end;

function IsNaN(const v:double):boolean;
var
  bits:uint64;
begin
  Move(v,bits,8);
  result:=(bits and $7FF0000000000000=$7FF0000000000000) and (bits and $000FFFFFFFFFFFFF<>0);
end;

function HasValue(const v:variant):boolean;
begin
  result:=not (VarIsEmpty(v) or VarIsNull(v));
end;

function PtrInside(ptr,base:pointer;size:UIntPtr):boolean;
var
  b,p:UIntPtr;
begin
  b:=UIntPtr(base);
  p:=UIntPtr(ptr);
  result:=(p>=b) and (p<b+size);
end;

function AlignUp(val:UIntPtr;align:cardinal):UIntPtr;
begin
  result:=(val+UIntPtr(align)-1) and (not UIntPtr(align-1));
end;

function AlignUp(val:pointer;align:cardinal):pointer;
begin
  result:=pointer((UIntPtr(val)+align-1) and not (align-1));
end;

function AlignDown(val:UIntPtr;align:cardinal):UIntPtr;
begin
  result:=val and (not UIntPtr(align-1));
end;

function AlignDown(val:pointer;align:cardinal):pointer;
begin
  result:=pointer(UIntPtr(val) and not (align - 1));
end;

function IsAligned(val:UIntPtr;align:cardinal):boolean;
begin
  result:=(val and (align - 1)) = 0;
end;

function IsAligned(val:pointer;align:cardinal):boolean;
begin
  result:=(UIntPtr(val) and (align - 1)) = 0;
end;

// =============================================================================
// Mem scope implementation
// =============================================================================

class procedure Mem.Clear(var data;size:UIntPtr);
begin
  FillChar(data,size,0);
end;

class function Mem.IsZero(var data;size:UIntPtr):boolean;
var
  pb:PByte;
  pc:^NativeUInt;
  i:UIntPtr;
begin
  result:=false;
  pb:=@data;
  if size<=8 then begin
    // unaligned version
    while size>0 do begin
      if pb^<>0 then exit;
      inc(pb); dec(size);
    end;
  end else begin
    // aligned version
    while UIntPtr(pb) and 7<>0 do begin
      if pb^<>0 then exit;
      inc(pb); dec(size);
    end;
    i:=size div sizeof(NativeUInt);
    pc:=pointer(pb);
    while i>0 do begin
      if pc^<>0 then exit;
      inc(pc);
      dec(i); dec(size,sizeof(NativeUInt));
    end;
    pb:=pointer(pc);
    while size>0 do begin
      if pb^<>0 then exit;
      inc(pb); dec(size);
    end;
  end;
  result:=true;
end;

class procedure Mem.Fill(var data;count:UIntPtr;value:byte);
begin
  FillChar(data,count,value);
end;

// Word pairs are filled as dwords to reuse the FillD fast path
class procedure Mem.FillW(var data;count:UIntPtr;value:word);
var
  p:PWord;
begin
  p:=@data;
  if (count>0) and (UIntPtr(p) and 2<>0) then begin // reach dword alignment
    p^:=value;
    inc(p);
    dec(count);
  end;
  if count>=2 then begin
    FillD(p^,count shr 1,value or (cardinal(value) shl 16));
    inc(p,count and not UIntPtr(1));
  end;
  if count and 1<>0 then p^:=value;
end;

{$IF Defined(CPUX64) or Defined(CPUX86)}
// SSE-optimized FillD implementation. data MUST be aligned by 4 byte
procedure FillD_SSE(var data; count: UIntPtr; value: cardinal); forward;

{$IFDEF CPUX64}
procedure FillD_SSE(var data; count: UIntPtr; value: cardinal); assembler;  {$IFDEF FPC} nostackframe; {$ENDIF}
// Windows x64 calling convention: RCX=data, RDX=count, R8=value
// Unix x64 calling convention: RDI=data, RSI=count, RDX=value
asm
  // The body uses only registers that are volatile in both ABIs (rax, rdx, r10, r11,
  // xmm0): nothing to save, so the routine stays a true leaf for Win64 unwinding.
  {$IFDEF MSWINDOWS}
  mov r10, rcx        // destination
  mov r11, rdx        // count
  mov eax, r8d        // value
  {$ELSE}
  mov r10, rdi        // destination
  mov r11, rsi        // count
  mov eax, edx        // value
  {$ENDIF}

  test r11, r11
  jz @done

  // Prepare SSE register with replicated value
  movd xmm0, eax
  pshufd xmm0, xmm0, 0  // xmm0 = [value, value, value, value]

  // Align to 16-byte boundary (address already aligned on 4, max 3 dwords to write)
@unaligned:
  test r10, 15
  jz @aligned
  mov [r10], eax
  add r10, 4
  dec r11
  jz @done            // exit if count exhausted
  jmp @unaligned

@aligned:
  // Calculate number of 16-byte blocks (4 dwords per block)
  mov rdx, r11
  shr rdx, 2           // rdx = blocks
  jz @tail

  // Process aligned blocks
@block_loop:
  movdqa [r10], xmm0
  add r10, 16
  dec rdx
  jnz @block_loop

  // Handle remaining dwords (0-3)
  and r11, 3
  jz @done

@tail:
  mov [r10], eax
  add r10, 4
  dec r11
  jnz @tail

@done:
  ret
end;
{$ELSE}
// x86 SSE implementation
procedure FillD_SSE(var data; count: UIntPtr; value: cardinal); assembler;  {$IFDEF FPC} nostackframe; {$ENDIF}
// Calling convention: EAX=data, EDX=count, ECX=value
asm
  push edi
  push ebx

  mov edi, eax        // destination
  mov ebx, ecx        // save value to EBX
  mov ecx, edx        // count

  test ecx, ecx
  jz @done

  // Prepare SSE register with replicated value
  movd xmm0, ebx
  pshufd xmm0, xmm0, 0  // xmm0 = [value, value, value, value]

  // Align to 16-byte boundary (address already aligned on 4, max 3 dwords to write)
@unaligned:
  test edi, 15
  jz @aligned
  mov [edi], ebx
  add edi, 4
  dec ecx
  jz @done            // exit if count exhausted
  jmp @unaligned

@aligned:
  // Calculate number of 16-byte blocks (4 dwords per block)
  mov edx, ecx
  shr edx, 2           // edx = blocks
  jz @tail

  // Process aligned blocks
@block_loop:
  movdqa [edi], xmm0
  add edi, 16
  dec edx
  jnz @block_loop

  // Handle remaining dwords (0-3)
  and ecx, 3
  jz @done

@tail:
  mov [edi], ebx
  add edi, 4
  dec ecx
  jnz @tail

@done:
  pop ebx
  pop edi
end;
{$ENDIF}
{$IFEND}

class procedure Mem.FillD(var data;count:UIntPtr;value:cardinal);
{$IF Defined(CPUX64) or Defined(CPUX86)}
var
  p: PCardinal;
begin
  // Use SSE optimization only if:
  // - SSE available and count is large enough (>= 16)
  // - Address is aligned on dword boundary (unaligned SSE is complex and rare)
  if cpuFeatures.SSE and (count>=16) and (UIntPtr(@data) and 3=0) then
    FillD_SSE(data,count,value)
  else
  begin
    // Fallback to simple implementation
    p := @data;
    while count > 0 do
    begin
      p^ := value;
      inc(p);
      dec(count);
    end;
  end;
end;
{$ELSE}
var
  p:PCardinal;
begin
  // Fallback for non-x86 platforms
  p:=@data;
  while count>0 do begin
    p^:=value;
    inc(p);
    dec(count);
  end;
end;
{$IFEND}

class procedure Mem.FillQ(var data;count:UIntPtr;value:uint64);
var
  p:PUInt64;
begin
  // equal halves (0, -1, repeated patterns) are a dword fill
  if cardinal(value)=cardinal(value shr 32) then begin
    FillD(data,count*2,cardinal(value));
    exit;
  end;
  p:=@data;
  while count>0 do begin
    p^:=value;
    inc(p);
    dec(count);
  end;
end;

// A float is filled by its bit pattern
class procedure Mem.FillF(var data;count:UIntPtr;value:single);
var
  bits:cardinal absolute value;
begin
  FillD(data,count,bits);
end;

class procedure Mem.Shift(var data;sizeInBytes,shiftOffset:integer);
var
  sour,dest:PByte;
begin
  sour:=@data; dest:=@data;
  if shiftOffset>0 then begin
    inc(dest,shiftOffset);
    move(sour^,dest^,sizeInBytes-shiftOffset);
  end else begin
    inc(sour,-shiftOffset);
    move(sour^,dest^,sizeInBytes+shiftOffset);
  end;
end;

class procedure Mem.Copy(const src;var dst;size:UIntPtr);
begin
  move(src,dst,size);
end;

class function Mem.Equal(const a,b;size:UIntPtr):boolean;
begin
  result:=CompareMem(@a,@b,size);
end;


// =============================================================================
// Bits scope implementation
// =============================================================================

class function Bits.HasAll(v,flagMask:cardinal):boolean;
begin
  result:=v and flagMask=flagMask;
end;

class function Bits.HasAll(v,flagMask:uint64):boolean;
begin
  result:=v and flagMask=flagMask;
end;

class function Bits.HasAny(v,flagMask:cardinal):boolean;
begin
  result:=v and flagMask<>0;
end;

class function Bits.HasAny(v,flagMask:uint64):boolean;
begin
  result:=v and flagMask<>0;
end;

class procedure Bits.SetFlag(var v:byte;flagMask:byte);
begin
  v:=v or flagMask;
end;

class procedure Bits.SetFlag(var v:word;flagMask:word);
begin
  v:=v or flagMask;
end;

class procedure Bits.SetFlag(var v:cardinal;flagMask:cardinal);
begin
  v:=v or flagMask;
end;

class procedure Bits.SetFlag(var v:uint64;flagMask:uint64);
begin
  v:=v or flagMask;
end;

class procedure Bits.Clear(var v:byte;flagMask:byte);
begin
  v:=v and not flagMask;
end;

class procedure Bits.Clear(var v:word;flagMask:word);
begin
  v:=v and not flagMask;
end;

class procedure Bits.Clear(var v:cardinal;flagMask:cardinal);
begin
  v:=v and not flagMask;
end;

class procedure Bits.Clear(var v:uint64;flagMask:uint64);
begin
  v:=v and not flagMask;
end;

class procedure Bits.Modify(var v:byte;flagMask:byte;newValue:boolean);
begin
  if newValue then v:=v or flagMask
  else v:=v and not flagMask;
end;

class procedure Bits.Modify(var v:word;flagMask:word;newValue:boolean);
begin
  if newValue then v:=v or flagMask
  else v:=v and not flagMask;
end;

class procedure Bits.Modify(var v:cardinal;flagMask:cardinal;newValue:boolean);
begin
  if newValue then v:=v or flagMask
  else v:=v and not flagMask;
end;

class procedure Bits.Modify(var v:uint64;flagMask:uint64;newValue:boolean);
begin
  if newValue then v:=v or flagMask
  else v:=v and not flagMask;
end;

class function Bits.Get(data:cardinal;index:integer):boolean;
begin
  result:=data and (cardinal(1) shl index)<>0;
end;

class function Bits.Get(data:uint64;index:integer):boolean;
begin
  result:=data and (uint64(1) shl index)<>0;
end;

class procedure Bits.SetBit(var data:byte;index:integer;value:boolean=true);
begin
  if value then data:=data or (byte(1) shl index)
  else data:=data and not (byte(1) shl index);
end;

class procedure Bits.SetBit(var data:word;index:integer;value:boolean=true);
begin
  if value then data:=data or (word(1) shl index)
  else data:=data and not (word(1) shl index);
end;

class procedure Bits.SetBit(var data:cardinal;index:integer;value:boolean=true);
begin
  if value then data:=data or (cardinal(1) shl index)
  else data:=data and not (cardinal(1) shl index);
end;

class procedure Bits.SetBit(var data:uint64;index:integer;value:boolean=true);
begin
  if value then data:=data or (uint64(1) shl index)
  else data:=data and not (uint64(1) shl index);
end;

const
  BITS_FIELD_MASK:array[0..32] of cardinal=(0,1,3,7,15,31,63,127,255,
    $1FF,$3FF,$7FF,$FFF,$1FFF,$3FFF,$7FFF,$FFFF,
    $1FFFF,$3FFFF,$7FFFF,$FFFFF,$1FFFFF,$3FFFFF,$7FFFFF,$FFFFFF,
    $1FFFFFF,$3FFFFFF,$7FFFFFF,$FFFFFFF,$1FFFFFFF,$3FFFFFFF,$7FFFFFFF,$FFFFFFFF);

class function Bits.GetBits(data:cardinal;index,size:integer):cardinal;
begin
  ASSERT((size>=0) and (size<=32));
  ASSERT((index>=0) and (index+size<=32));
  result:=(data shr index) and BITS_FIELD_MASK[size];
end;

class function Bits.GetBits(data:uint64; index,size:integer):uint64;
begin
  ASSERT((size>=0) and (size<=32));
  ASSERT((index>=0) and (index+size<=64));
  result:=(data shr index) and BITS_FIELD_MASK[size];
end;

class procedure Bits.SetBits(var data:byte;index,size,value:integer);
var
  fieldMask:byte;
begin
  ASSERT((size>=0) and (size<=8));
  ASSERT((index>=0) and (index+size<=8));
  fieldMask:=byte(BITS_FIELD_MASK[size] shl index);
  data:=(data and not fieldMask) or byte((cardinal(value) and BITS_FIELD_MASK[size]) shl index);
end;

class procedure Bits.SetBits(var data:word;index,size,value:integer);
var
  fieldMask:word;
begin
  ASSERT((size>=0) and (size<=16));
  ASSERT((index>=0) and (index+size<=16));
  fieldMask:=word(BITS_FIELD_MASK[size] shl index);
  data:=(data and not fieldMask) or word((cardinal(value) and BITS_FIELD_MASK[size]) shl index);
end;

class procedure Bits.SetBits(var data:cardinal;index,size,value:integer);
var
  fieldMask:cardinal;
begin
  ASSERT((size>=0) and (size<=32));
  ASSERT((index>=0) and (index+size<=32));
  fieldMask:=BITS_FIELD_MASK[size] shl index;
  data:=(data and not fieldMask) or ((cardinal(value) and BITS_FIELD_MASK[size]) shl index);
end;

class procedure Bits.SetBits(var data:uint64;index,size,value:integer);
var
  fieldMask:uint64;
begin
  ASSERT((size>=0) and (size<=32));
  ASSERT((index>=0) and (index+size<=64));
  fieldMask:=uint64(BITS_FIELD_MASK[size]) shl index;
  data:=(data and not fieldMask) or ((uint64(value) and uint64(BITS_FIELD_MASK[size])) shl index);
end;

class function Bits.Pack(b0,b1:byte):word;
begin
 result:=b0+word(b1) shl 8;
end;

class function Bits.Pack(b0,b1,b2,b3:byte):cardinal;
begin
 result:=b0+cardinal(b1) shl 8+cardinal(b2) shl 16+cardinal(b3) shl 24;
end;

class function Bits.Pack(b0,b1,b2,b3,b4,b5,b6,b7:byte):UInt64;
begin
 result:=b0+UInt64(b1) shl 8+UInt64(b2) shl 16+UInt64(b3) shl 24+
         UInt64(b4) shl 32+UInt64(b5) shl 40+UInt64(b6) shl 48+UInt64(b7) shl 56;
end;

class function Bits.PackW(w0,w1:word):cardinal;
begin
 result:=w0+cardinal(w1) shl 16;
end;

class function Bits.PackW(w0,w1,w2,w3:word):UInt64;
begin
 result:=w0+UInt64(w1) shl 16+UInt64(w2) shl 32+UInt64(w3) shl 48;
end;

class function Bits.GetByte(data:cardinal;index:integer):byte;
begin
 result:=byte(data shr (index*8));
end;

class function Bits.GetByte(data:UInt64;index:integer):byte;
begin
 result:=byte(data shr (index*8));
end;

class function Bits.GetWord(data:cardinal;index:integer):word;
begin
 result:=word(data shr (index*16));
end;

class function Bits.GetWord(data:UInt64;index:integer):word;
begin
 result:=word(data shr (index*16));
end;

class function Bits.SwapWords(v:cardinal):cardinal;
begin
  result:=(v shl 16) or (v shr 16);
end;

{ Sort }

type
  TSortFieldCmp=function(a,b:PByte):integer;

function CmpInt(a,b:PByte):integer;
var
  av,bv:integer;
begin
  av:=PInteger(a)^;
  bv:=PInteger(b)^;
  if av<bv then result:=-1
  else
  if av>bv then result:=1
  else
    result:=0;
end;

function CmpFloat(a,b:PByte):integer;
var
  av,bv:single;
begin
  av:=PSingle(a)^;
  bv:=PSingle(b)^;
  if av<bv then result:=-1
  else
  if av>bv then result:=1
  else
    result:=0;
end;

function CmpDouble(a,b:PByte):integer;
var
  av,bv:double;
begin
  av:=PDouble(a)^;
  bv:=PDouble(b)^;
  if av<bv then result:=-1
  else
  if av>bv then result:=1
  else
    result:=0;
end;

function CmpString8(a,b:PByte):integer;
var
  av,bv:String8;
begin
  av:=PString8(a)^;
  bv:=PString8(b)^;
  if av<bv then result:=-1
  else
  if av>bv then result:=1
  else
    result:=0;
end;

procedure InternalSort(var items;itemSize,itemCount,offset:integer;asc:boolean;cmp:TSortFieldCmp);
  procedure QuickSort(data:pointer;a,b:integer);
  var
    lo,hi,pivotIndex,c:integer;
    loVal,hiVal,pivotVal:PByte;
  begin
    lo:=a;
    hi:=b;
    pivotIndex:=(a+b) div 2;
    repeat
      pivotVal:=PByte(UIntPtr(data)+UIntPtr(pivotIndex*itemSize+offset));
      loVal:=PByte(UIntPtr(data)+UIntPtr(lo*itemSize+offset));
      c:=cmp(loVal,pivotVal);
      if asc then
        while c<0 do begin
          inc(lo);
          loVal:=PByte(UIntPtr(data)+UIntPtr(lo*itemSize+offset));
          c:=cmp(loVal,pivotVal);
        end
      else
        while c>0 do begin
          inc(lo);
          loVal:=PByte(UIntPtr(data)+UIntPtr(lo*itemSize+offset));
          c:=cmp(loVal,pivotVal);
        end;

      pivotVal:=PByte(UIntPtr(data)+UIntPtr(pivotIndex*itemSize+offset));
      hiVal:=PByte(UIntPtr(data)+UIntPtr(hi*itemSize+offset));
      c:=cmp(hiVal,pivotVal);
      if asc then
        while c>0 do begin
          dec(hi);
          hiVal:=PByte(UIntPtr(data)+UIntPtr(hi*itemSize+offset));
          c:=cmp(hiVal,pivotVal);
        end
      else
        while c<0 do begin
          dec(hi);
          hiVal:=PByte(UIntPtr(data)+UIntPtr(hi*itemSize+offset));
          c:=cmp(hiVal,pivotVal);
        end;

      if lo<=hi then begin
        if lo<>hi then begin
          Swap(pointer(UIntPtr(data)+UIntPtr(lo*itemSize))^,pointer(UIntPtr(data)+UIntPtr(hi*itemSize))^,itemSize);
          if lo=pivotIndex then
            pivotIndex:=hi
          else
          if hi=pivotIndex then
            pivotIndex:=lo;
        end;
        inc(lo);
        dec(hi);
      end;
    until lo>hi;
    if hi>a then QuickSort(data,a,hi);
    if lo<b then QuickSort(data,lo,b);
  end;
begin
  if itemCount<2 then exit;
  QuickSort(@items,0,itemCount-1);
end;

class procedure Sort.ByInt(var items;itemSize,itemCount,offset:integer;asc:boolean=true);
begin
  InternalSort(items,itemSize,itemCount,offset,asc,@CmpInt);
end;

class procedure Sort.ByFloat(var items;itemSize,itemCount,offset:integer;asc:boolean=true);
begin
  InternalSort(items,itemSize,itemCount,offset,asc,@CmpFloat);
end;

class procedure Sort.ByDouble(var items;itemSize,itemCount,offset:integer;asc:boolean=true);
begin
  InternalSort(items,itemSize,itemCount,offset,asc,@CmpDouble);
end;

class procedure Sort.ByStr(var items;itemSize,itemCount,offset:integer;asc:boolean=true);
begin
  InternalSort(items,itemSize,itemCount,offset,asc,@CmpString8);
end;

// =============================================================================
// half (16-bit float) implementation
// =============================================================================

class operator half.Implicit(const f:single):half;
var
  bits:cardinal absolute f;
  mant,mag,midpoint:cardinal;
  exp,shift:integer;
begin
  exp:=(bits shr 23) and $FF;
  mant:=bits and $7FFFFF;
  if exp>142 then begin
    mag:=$7C00; // overflow or infinity
    if (exp=255) and (mant<>0) then
      mag:=mag or $0200 or (mant shr 13); // quiet NaN, keep high payload bits
  end else if exp<102 then
    mag:=0 // below half the smallest subnormal
  else begin
    if exp<113 then begin
      // Subnormal: include the implicit leading bit and align to units of 2^-24.
      mant:=mant or $800000;
      shift:=126-exp;
      mag:=0;
    end else begin
      shift:=13;
      mag:=(exp-112) shl 10;
    end;
    // Round to nearest, ties to even. Addition carries into the exponent,
    // including the transitions to the smallest normal and to infinity.
    midpoint:=cardinal(1) shl (shift-1);
    inc(mag,(mant+midpoint-1+((mant shr shift) and 1)) shr shift);
  end;
  result.value:=word(mag or ((bits shr 16) and $8000));
end;

class operator half.Implicit(const h:half):single;
var
  bits,mant:cardinal;
  exp:integer;
begin
  exp:=(h.value shr 10) and $1F;
  mant:=h.value and $03FF;
  if exp=0 then begin
    if mant<>0 then begin
      // Normalize a subnormal before removing the leading bit.
      exp:=113;
      while mant<$0400 do begin
        mant:=mant shl 1;
        dec(exp);
      end;
      mant:=mant and $03FF;
    end;
  end else if exp=31 then begin
    exp:=255;
    if mant<>0 then mant:=mant or $0200;
  end else
    inc(exp,112); // exponent bias 15 -> 127
  bits:=(cardinal(h.value and $8000) shl 16) or (cardinal(exp) shl 23) or (mant shl 13);
  move(bits,result,SizeOf(bits));
end;

// =============================================================================
// CPU detection implementation
// =============================================================================

procedure CheckCPU;
{$IF Defined(CPUX64) or Defined(CPUx86_64) or Defined(CPUx86)}
{$IFDEF CPUx86}
const
  rip = 0;
{$ENDIF}
asm
  {$IFDEF CPUx86}
  push ebx
  {$ELSE}
  push rbx
  {$ENDIF}
  xor eax,eax
  cpuid
  cmp eax,7
  jb @01
  mov eax,7
  xor ecx,ecx
  cpuid
  {$IFDEF DELPHI}
  bt ebx,5
  adc cpuFeatures.avx2,0
  bt ebx,3
  adc cpuFeatures.bmi1,0
  bt ebx,8
  adc cpuFeatures.bmi2,0
  bt ebx,9        // ERMSB = EBX bit 9
  adc cpuFeatures.ermsb,0
  {$ELSE}
  bt ebx,5
  adc byte ptr [cpuFeatures.avx2+rip],0
  bt ebx,3
  adc byte ptr [cpuFeatures.bmi1+rip],0
  bt ebx,8
  adc byte ptr [cpuFeatures.bmi2+rip],0
  bt ebx,9        // ERMSB = EBX bit 9
  adc byte ptr [cpuFeatures.ermsb+rip],0
  {$ENDIF}
@01:
  mov eax,1
  cpuid
  mov [cpuFeatures.version+rip],eax
  mov [cpuFeatures.flags1+rip],edx
  mov [cpuFeatures.flags2+rip],ecx
  mov [cpuFeatures.flags3+rip],ebx
  {$IFDEF DELPHI}
  bt edx,23
  adc cpuFeatures.mmx,0
  bt edx,25
  adc cpuFeatures.sse,0
  bt edx,26
  adc cpuFeatures.sse2,0
  bt ecx,0
  adc cpuFeatures.sse3,0
  bt ecx,9
  adc cpuFeatures.ssse3,0
  bt ecx,19
  adc cpuFeatures.sse4,0
  bt ecx,20
  adc cpuFeatures.sse42,0
  bt ecx,28
  adc cpuFeatures.avx,0
  bt ecx,25
  adc cpuFeatures.aes,0
  bt ecx,30
  adc cpuFeatures.rdrand,0
  bt ecx,31
  adc cpuFeatures.hypervisor,0
  {$ELSE}
  bt edx,23
  adc byte ptr [cpuFeatures.mmx+rip],0
  bt edx,25
  adc byte ptr [cpuFeatures.sse+rip],0
  bt edx,26
  adc byte ptr [cpuFeatures.sse2+rip],0
  bt ecx,0
  adc byte ptr [cpuFeatures.sse3+rip],0
  bt ecx,9
  adc byte ptr [cpuFeatures.ssse3+rip],0
  bt ecx,19
  adc byte ptr [cpuFeatures.sse4+rip],0
  bt ecx,20
  adc byte ptr [cpuFeatures.sse42+rip],0
  bt ecx,28
  adc byte ptr [cpuFeatures.avx+rip],0
  bt ecx,25
  adc byte ptr [cpuFeatures.aes+rip],0
  bt ecx,30
  adc byte ptr [cpuFeatures.rdrand+rip],0
  bt ecx,31
  adc byte ptr [cpuFeatures.hypervisor+rip],0
  {$ENDIF}
  {$IFDEF CPUx86}
  pop ebx
  {$ELSE}
  pop rbx
  {$ENDIF}
end;
{$ELSE}
begin
  // non-x86 platforms: no CPUID available
end;
{$IFEND}

procedure InitTimer;
var
  freq:int64;
begin
{$IFDEF MSWINDOWS}
  windows.QueryPerformanceFrequency(freq);
{$ELSE}
  freq:=1000000;
{$ENDIF}
  QPC(qpcBase);
  timerMul:=1.0/freq;
  timerMulMs:=1000.0/freq;
  timerMulUs:=1000000.0/freq;
end;

// =============================================================================
// EBaseException
// =============================================================================
constructor EBaseException.Create(const msg:string);
var
  frames:TCallStack;
  count,i:integer;
  stackStr:string;
begin
  // capture call stack (skip=1 to skip constructor itself)
  count:=Stack.Trace(frames,1);
  if count>0 then begin
    FAddress:=NativeUInt(frames[0]);
    stackStr:='[';
    for i:=0 to count-1 do begin
      stackStr:=stackStr+string(Conv.ToStr(frames[i]));
      if i<count-1 then stackStr:=stackStr+'->';
    end;
    stackStr:=stackStr+'] ';
  end else begin
    FAddress:=0;
    stackStr:='';
  end;
  inherited Create(stackStr+msg);
end;

constructor EBaseException.Create(const msg:string; fields:array of const);
begin
  Create(Format(msg,fields));
end;

function ExceptionMsg(const e:Exception):string;
{$IFDEF FPC}
var
  i,count:integer;
  frames:PPointer;
{$ENDIF}
begin
  if e is EBaseException then
    result:=e.Message  // already contains stack trace
  else begin
    result:='['+string(Conv.ToStr(ExceptAddr));
    {$IFDEF FPC}
    count:=ExceptFrameCount;
    frames:=PPointer(ExceptFrames);
    if frames<>nil then
      for i:=0 to count-1 do
        result:=result+'->'+string(Conv.ToStr(frames[i]));
    {$ENDIF}
    result:=result+'] '+e.Message;
  end;
end;

procedure NotImplemented(msg:string='');
begin
  raise EError.Create('Not implemented: '+msg);
end;

procedure NotSupported(msg:string='');
begin
  raise EError.Create('Not supported: '+msg);
end;

// =============================================================================
// Time scope implementation
// =============================================================================
{$IFDEF MSWINDOWS}
var
  preciseTimeSupport:integer=0; // 0=unknown, 1=supported, -1=not supported
  GetSystemTimePreciseAsFileTime:procedure(out time:TFileTime); stdcall;

function GetPreciseUTCFileTime(out ft:TFileTime):boolean;
var
  p:pointer;
begin
  if preciseTimeSupport=0 then begin
    p:=GetProcAddress(GetModuleHandle('kernel32.dll'),'GetSystemTimePreciseAsFileTime');
    if p<>nil then begin
      preciseTimeSupport:=1; // supported
      GetSystemTimePreciseAsFileTime:=p;
    end else
      preciseTimeSupport:=-1; // not supported
  end;

  if preciseTimeSupport>0 then begin
    GetSystemTimePreciseAsFileTime(ft);
    result:=true;
  end else begin
    GetSystemTimeAsFileTime(ft);
    result:=false;
  end;
end;
{$ENDIF}

class function Time.UTC:TDateTime;
{$IFDEF MSWINDOWS}
var
  ft:TFileTime;
  st:TSystemTime;
begin
  GetPreciseUTCFileTime(ft);
  FileTimeToSystemTime(ft,st);
  result:=SystemTimeToDateTime(st);
end;
{$ELSE}
{$IFDEF UNIX}
begin
  result:=LocalTimeToUniversal(SysUtils.Now);
end;
{$ELSE}
{$IFDEF IOS}
begin
  result:=SysUtils.Now+(NSTimeZone.localTimeZone.secondsFromGMT)/86400;
end;
{$ELSE}
var
  st:TSystemTime;
begin
  GetSystemTime(st);
  result:=SystemTimeToDateTime(st);
end;
{$ENDIF}
{$ENDIF}
{$ENDIF}

class function Time.Now:TDateTime;
{$IFDEF MSWINDOWS}
var
  ft,localFt:TFileTime;
  st:TSystemTime;
begin
  GetPreciseUTCFileTime(ft);
  FileTimeToLocalFileTime(ft,localFt);
  FileTimeToSystemTime(localFt,st);
  result:=SystemTimeToDateTime(st);
end;
{$ELSE}
begin
  result:=SysUtils.Now;
end;
{$ENDIF}

class function Time.Stamp:string8;
{$IFDEF MSWINDOWS}
var
  st:TSystemTime;
  ft:TFileTime;
begin
  GetPreciseUTCFileTime(ft);
  FileTimeToSystemTime(ft,st);
  // format: HH:MM:SS.mmm
  result:=chr(48+st.wHour div 10)+chr(48+st.wHour mod 10)+':'+
          chr(48+st.wMinute div 10)+chr(48+st.wMinute mod 10)+':'+
          chr(48+st.wSecond div 10)+chr(48+st.wSecond mod 10)+'.'+
          chr(48+st.wMilliseconds div 100)+chr(48+(st.wMilliseconds div 10) mod 10)+chr(48+st.wMilliseconds mod 10);
end;
{$ELSE}
var
  hour,minute,second,msec:word;
begin
  DecodeTime(Time.UTC,hour,minute,second,msec);
  // format: HH:MM:SS.mmm
  result:=chr(48+hour div 10)+chr(48+hour mod 10)+':'+
          chr(48+minute div 10)+chr(48+minute mod 10)+':'+
          chr(48+second div 10)+chr(48+second mod 10)+'.'+
          chr(48+msec div 100)+chr(48+(msec div 10) mod 10)+chr(48+msec mod 10);
end;
{$ENDIF}

class function Time.Ticks:int64;
var
  t:int64;
begin
  {$IFDEF TIME_OVERRIDE}
  if timeOverrideUs<>0 then exit(timeOverrideUs div 1000);
  {$ENDIF}
  QPC(t);
  result:=Round((t-qpcBase)*timerMulMs);
end;

class function Time.TicksUs:int64;
var
  t:int64;
begin
  {$IFDEF TIME_OVERRIDE}
  if timeOverrideUs<>0 then exit(timeOverrideUs);
  {$ENDIF}
  QPC(t);
  result:=Round((t-qpcBase)*timerMulUs);
end;

class function Time.TicksSec:double;
var
  t:int64;
begin
  {$IFDEF TIME_OVERRIDE}
  if timeOverrideUs<>0 then exit(timeOverrideUs*0.000001);
  {$ENDIF}
  QPC(t);
  result:=(t-qpcBase)*timerMul;
end;

class procedure Time.Sleep(ms:integer);
begin
  {$IFDEF MSWINDOWS}
  Windows.Sleep(ms);
  {$ELSE}
  SysUtils.Sleep(ms);
  {$ENDIF}
end;

{$IFDEF TIME_OVERRIDE}
class procedure Time.Override(timeUs:int64);
begin
  timeOverrideUs:=timeUs;
end;
{$ENDIF}


procedure SystemMessage(const msg:String8);
const
  smLog=TSystemMessageFlag.smLog;
  smStdErr=TSystemMessageFlag.smStdErr;
  smDebugOutput=TSystemMessageFlag.smDebugOutput;
  smMessageBox=TSystemMessageFlag.smMessageBox;
  smRaise=TSystemMessageFlag.smRaise;
var
  flags:TSystemMessageFlags;
begin
  flags:=systemMessageFlags;
  if unattendedCount>0 then flags:=flags-unattendedOff;
  if (smLog in flags) and Assigned(OnSystemMessage) then
    OnSystemMessage(msg);
  {$IFDEF MSWINDOWS}
  if smDebugOutput in flags then
    if IsDebuggerPresent then
      OutputDebugStringA(PAnsiChar(msg));
  if smMessageBox in flags then
    MessageBoxA(0,PAnsiChar(msg),'Error',MB_ICONERROR);
  {$ENDIF}
  if smStdErr in flags then
    WriteLn({$IFDEF FPC}StdErr{$ELSE}ErrOutput{$ENDIF},msg);
  if smRaise in flags then
    raise EFatalError.Create(msg);
end;

procedure DetectConsole;
{$IFDEF MSWINDOWS}
const
  STD_OUTPUT_HANDLE=cardinal(-11);
  INVALID_HANDLE_VALUE=THandle(-1);
var
  h:THandle;
begin
  h:=GetStdHandle(STD_OUTPUT_HANDLE);
  hasConsole:=(h<>0) and (h<>INVALID_HANDLE_VALUE);
end;
{$ELSE}
begin
  hasConsole:=true;
end;
{$ENDIF}

// --- Env -----------------------------------------------------------------------

var
  envExeName:String8;
  envParams:array of String8; // command-line arguments, [0] - the first one after the executable

{$IFDEF MSWINDOWS}
function CommandLineToArgvW(cmdLine:PWideChar;out numArgs:integer):PPWideChar; stdcall; external 'shell32.dll';

// Read once at startup in UTF-16: the ANSI ParamStr of FPC loses what the code page can't encode
procedure InitEnv;
 var
  buf:UnicodeString;
  len,i,n:integer;
  argv:PPWideChar;
 begin
  len:=MAX_PATH;
  repeat
   SetLength(buf,len);
   n:=GetModuleFileNameW(0,PWideChar(buf),len);
   if n<len then break; // a truncated name fills the buffer: grow it
   len:=len*2;
  until len>65536;
  SetLength(buf,n);
  if buf<>'' then envExeName:=UTF8Encode(buf)
   else envExeName:=String8(System.ParamStr(0));
  argv:=CommandLineToArgvW(GetCommandLineW,n);
  if argv=nil then exit;
  if n>1 then SetLength(envParams,n-1);
  for i:=1 to n-1 do
   envParams[i-1]:=UTF8Encode(UnicodeString(PPWideChar(PByte(argv)+i*SizeOf(PWideChar))^));
  LocalFree(HLOCAL(argv));
 end;
{$ELSE}
procedure InitEnv;
 var
  i:integer;
 begin
  envExeName:=String8(System.ParamStr(0));
  SetLength(envParams,System.ParamCount);
  for i:=1 to System.ParamCount do
   envParams[i-1]:=String8(System.ParamStr(i));
 end;
{$ENDIF}

class function Env.ExeName:String8;
 begin
  result:=envExeName;
 end;

class function Env.ParamCount:integer;
 begin
  result:=length(envParams);
 end;

class function Env.ParamStr(index:integer):String8;
 begin
  if index=0 then exit(envExeName);
  if (index<1) or (index>length(envParams)) then exit('');
  result:=envParams[index-1];
 end;

class function Env.GetVar(const name:String8):String8;
 {$IFDEF MSWINDOWS}
 var
  wName,buf:UnicodeString;
  n:cardinal;
 begin
  result:='';
  wName:=UnicodeString(name);
  n:=GetEnvironmentVariableW(PWideChar(wName),nil,0); // size with #0, 0 - not set
  if n=0 then exit;
  SetLength(buf,n);
  n:=GetEnvironmentVariableW(PWideChar(wName),PWideChar(buf),n);
  SetLength(buf,n);
  result:=UTF8Encode(buf);
 end;
 {$ELSE}
 begin
  result:=String8(SysUtils.GetEnvironmentVariable(string(name)));
 end;
 {$ENDIF}

// --- Standard storage directories --------------------------------------------

function AppendDelim(const s:String8):String8;
 begin
  result:=s;
  if (result<>'') and (result[Length(result)]<>PathDelim) then
    result:=result+PathDelim;
 end;

function GetSystemTempDir:String8;
 {$IFDEF MSWINDOWS}
 var
  buf:array[0..MAX_PATH] of WideChar;
  len:cardinal;
 begin
  len:=GetTempPathW(Length(buf),@buf[0]); // UTF-16: the ANSI version loses non-ANSI user names
  if (len>0) and (len<cardinal(Length(buf))) then
   result:=UTF8Encode(UnicodeString(PWideChar(@buf[0])))
  else begin
   result:=Env.GetVar('TEMP');
   if result='' then result:=Env.GetVar('TMP');
  end;
  if result='' then result:='.';
  result:=AppendDelim(result);
 end;
 {$ELSE}
 begin
  result:=Env.GetVar('TMPDIR');
  if result='' then result:='/tmp';
  result:=AppendDelim(result);
 end;
 {$ENDIF}

// The folder of the executable (with the delimiter) and its name without the extension.
// Scanned as UTF-8 bytes: the RTL path functions take string - ANSI under FPC on Windows
procedure SplitExeName(out dir,name:String8);
 var
  exe:String8;
  i,dot:integer;
 begin
  exe:=Env.ExeName;
  i:=length(exe);
  while (i>0) and not (exe[i] in ['\','/']) do dec(i);
  dir:=Copy(exe,1,i);
  name:=Copy(exe,i+1,length(exe)-i);
  dot:=length(name);
  while (dot>0) and (name[dot]<>'.') do dec(dot);
  if dot>1 then SetLength(name,dot-1);
 end;

procedure InitBaseDir;
 var
  exeDir,exeName:String8;
  {$IFDEF DARWIN}
  suffix:String8;
  {$ENDIF}
 begin
  bundleMode:=false;
  SplitExeName(exeDir,exeName);
  exeDir:=AppendDelim(exeDir);
  {$IFDEF DARWIN}
  // Inside a macOS/iOS .app the executable sits in Contents/MacOS/; resources
  // live in the sibling Contents/Resources/. Detect that layout and redirect.
  suffix:='Contents'+PathDelim+'MacOS'+PathDelim;
  if (Length(exeDir)>Length(suffix)) and
     (Copy(exeDir,Length(exeDir)-Length(suffix)+1,Length(suffix))=suffix) then begin
    BaseDir:=Copy(exeDir,1,Length(exeDir)-Length('MacOS'+PathDelim))+'Resources'+PathDelim;
    bundleMode:=true;
  end else
  {$ENDIF}
    BaseDir:=exeDir;
 end;

// A directory name can't contain the characters reserved by the filesystem, so an
// app name that came from a window title doesn't silently produce an uncreatable path
function SanitizeDirName(const name:String8):String8;
 var
  i:integer;
 begin
  result:=name;
  for i:=1 to length(result) do
   if result[i] in ['\','/',':','*','?','"','<','>','|',#0..#31] then result[i]:='_';
  while (length(result)>0) and (result[1]=' ') do Delete(result,1,1);
  // Windows drops trailing dots and spaces from a folder name
  while (length(result)>0) and (result[length(result)] in [' ','.']) do
   SetLength(result,length(result)-1);
 end;

procedure SetupStorageDirs(const appName:String8; const bundleId:String8='');
 var
  name,home,exeDir:String8;
 begin
  name:=SanitizeDirName(appName);
  if name='' then SplitExeName(exeDir,name);
  {$IF defined(DARWIN)}
  // ~/Library — resolved via $HOME so a sandboxed (App Store) container works too.
  home:=Env.GetVar('HOME');
  if bundleId<>'' then AppDataDir:=home+'/Library/Application Support/'+bundleId+'/'
   else AppDataDir:=home+'/Library/Application Support/'+name+'/';
  LogDir:=home+'/Library/Logs/'+name+'/';
  TempDir:=GetSystemTempDir+name+'/';
  {$ELSEIF defined(ANDROID)}
  // Android's app-private dir comes from JNI (Apus.Android assigns AppDataDir);
  // derive the rest from it. Fall back to temp if not yet populated.
  if AppDataDir='' then AppDataDir:=GetSystemTempDir+name+'/';
  LogDir:=AppDataDir;
  TempDir:=GetSystemTempDir+name+'/';
  {$ELSEIF defined(MSWINDOWS)}
  home:=Env.GetVar('APPDATA');
  if home='' then home:=Env.GetVar('USERPROFILE')+'\AppData\Roaming';
  AppDataDir:=AppendDelim(home)+name+'\';
  home:=Env.GetVar('LOCALAPPDATA');
  if home='' then home:=AppDataDir
   else home:=AppendDelim(home)+name+'\';
  LogDir:=home+'Logs\';
  TempDir:=GetSystemTempDir+name+'\';
  {$ELSE}
  // Linux / generic Unix — XDG Base Directory spec with $HOME fallbacks.
  home:=Env.GetVar('HOME');
  AppDataDir:=Env.GetVar('XDG_DATA_HOME');
  if AppDataDir='' then AppDataDir:=home+'/.local/share';
  AppDataDir:=AppendDelim(AppDataDir)+name+'/';
  LogDir:=Env.GetVar('XDG_STATE_HOME');
  if LogDir='' then LogDir:=home+'/.local/state';
  LogDir:=AppendDelim(LogDir)+name+'/';
  TempDir:=GetSystemTempDir+name+'/';
  {$ENDIF}
 end;

initialization
  CheckCPU;
  InitTimer;
  DetectConsole;
  InitEnv;
  InitBaseDir;
  SetupStorageDirs('');
  {$IFDEF MSWINDOWS}
  systemMessageFlags:=[TSystemMessageFlag.smLog,TSystemMessageFlag.smDebugOutput];
  if hasConsole then
    systemMessageFlags:=systemMessageFlags+[TSystemMessageFlag.smStdErr]
  else
    systemMessageFlags:=systemMessageFlags+[TSystemMessageFlag.smMessageBox];
  {$ELSE}
  systemMessageFlags:=[TSystemMessageFlag.smLog,TSystemMessageFlag.smStdErr];
  {$ENDIF}
end.

