{$APPTYPE CONSOLE}
{$R+}  // Range checking
{$Q+}  // Overflow checking
program TestCore;
uses
  SysUtils,{$IFDEF MSWINDOWS}Windows,{$ENDIF}
  Apus.Core,
  Apus.Conv;

{$INCLUDE Test.inc}

type
  TSortRec=packed record
    i:integer;
    f:single;
    d:double;
    s:String8;
  end;

procedure TestMinMax;
begin
  StartTest('Min/Max');
  // integer 2 args
  Check(Min(1,2)=1,'Min(1,2)');
  Check(Min(5,3)=3,'Min(5,3)');
  Check(Min(-1,1)=-1,'Min(-1,1)');
  Check(Max(1,2)=2,'Max(1,2)');
  Check(Max(5,3)=5,'Max(5,3)');
  Check(Max(-1,1)=1,'Max(-1,1)');
  // integer 3 args
  Check(Min(3,1,2)=1,'Min(3,1,2)');
  Check(Min(1,2,3)=1,'Min(1,2,3)');
  Check(Max(1,3,2)=3,'Max(1,3,2)');
  Check(Max(3,2,1)=3,'Max(3,2,1)');
  // single
  Check(Min(single(1.5),single(2.5))=1.5,'Min(1.5,2.5) single');
  Check(Max(single(1.5),single(2.5))=2.5,'Max(1.5,2.5) single');
  // double
  Check(Min(1.5,2.5)=1.5,'Min(1.5,2.5) double');
  Check(Max(1.5,2.5)=2.5,'Max(1.5,2.5) double');
  EndTest;
end;

procedure TestMinMaxCornerCases;
var
  sMin,sMax:single;
begin
  StartTest('Min/Max corner cases');

  // cardinal overloads: values above MaxInt must be preserved
  Check(Min(cardinal(3000000000),cardinal(4000000000))=cardinal(3000000000),
    'Min(cardinal,cardinal) should preserve >MaxInt values');
  Check(Max(cardinal(3000000000),cardinal(4000000000))=cardinal(4000000000),
    'Max(cardinal,cardinal) should preserve >MaxInt values');

  // int64 overloads: values outside integer range must be preserved
  Check(Min(int64(-5000000000),int64(7000000000))=int64(-5000000000),
    'Min(int64,int64) should preserve 64-bit range');
  Check(Max(int64(-5000000000),int64(7000000000))=int64(7000000000),
    'Max(int64,int64) should preserve 64-bit range');

  // uint64 overloads: values above cardinal range must be preserved
  Check(Min(uint64(5000000000),uint64(6000000000))=uint64(5000000000),
    'Min(uint64,uint64) should preserve >cardinal values');
  Check(Max(uint64(5000000000),uint64(6000000000))=uint64(6000000000),
    'Max(uint64,uint64) should preserve >cardinal values');

  // single(3 args): fractional part must be preserved
  sMin:=Min(single(2.75),single(3.5),single(1.25));
  sMax:=Max(single(2.75),single(3.5),single(1.25));
  Check(Abs(sMin-1.25)<0.0001,'Min(single,single,single) should preserve fraction');
  Check(Abs(sMax-3.5)<0.0001,'Max(single,single,single) should preserve fraction');
  EndTest;
end;

procedure TestClamp;
begin
  StartTest('Clamp/Sat');
  // integer
  Check(Clamp(5,0,10)=5,'Clamp(5,0,10)');
  Check(Clamp(-5,0,10)=0,'Clamp(-5,0,10)');
  Check(Clamp(15,0,10)=10,'Clamp(15,0,10)');
  // single
  Check(Clamp(single(0.5),single(0.0),single(1.0))=0.5,'Clamp single middle');
  Check(Clamp(single(-0.5),single(0.0),single(1.0))=0.0,'Clamp single below');
  Check(Clamp(single(1.5),single(0.0),single(1.0))=1.0,'Clamp single above');
  // Sat
  Check(Sat(single(0.5))=0.5,'Sat(0.5) single');
  Check(Sat(single(-0.5))=0.0,'Sat(-0.5) single');
  Check(Sat(single(1.5))=1.0,'Sat(1.5) single');
  Check(Sat(0.5)=0.5,'Sat(0.5) double');
  Check(Sat(-0.5)=0.0,'Sat(-0.5) double');
  Check(Sat(1.5)=1.0,'Sat(1.5) double');
  EndTest;
end;

procedure TestLerp;
var
  s0,s10,s05,sn05,s15,s1:single; // use variables to avoid FPC reinterpret cast issue
begin
  StartTest('Lerp/LerpC');
  s0:=0; s10:=10; s05:=0.5; sn05:=-0.5; s15:=1.5; s1:=1;
  Check(Abs(Lerp(s0,s10,s05)-5.0)<0.001,'Lerp(0,10,0.5) single');
  Check(Abs(Lerp(s0,s10,s0)-0.0)<0.001,'Lerp(0,10,0) single');
  Check(Abs(Lerp(s0,s10,s1)-10.0)<0.001,'Lerp(0,10,1) single');
  Check(Abs(Lerp(0.0,10.0,0.5)-5.0)<0.001,'Lerp(0,10,0.5) double');
  Check(Abs(Lerp(-10.0,10.0,0.5)-0.0)<0.001,'Lerp(-10,10,0.5) double');
  // LerpC - clamps t to [0,1]
  Check(Abs(LerpC(s0,s10,sn05)-0.0)<0.001,'LerpC(0,10,-0.5) clamped');
  Check(Abs(LerpC(s0,s10,s15)-10.0)<0.001,'LerpC(0,10,1.5) clamped');
  Check(Abs(LerpC(s0,s10,s05)-5.0)<0.001,'LerpC(0,10,0.5) normal');
  EndTest;
end;

var
  big1,big2:array[0..9999] of byte; // larger than the old 4 KB Swap buffer (global: not on the stack)

procedure TestSwap;
var
  a,b:integer;
  x,y:single;
  s1,s2:string;
  s81,s82:string8;
  rec1,rec2:record x,y:integer; end;
  i,bad:integer;
begin
  StartTest('Swap');
  a:=1; b:=2;
  Swap(a,b);
  Check((a=2) and (b=1),'Swap integer');

  x:=1.5; y:=2.5;
  Swap(x,y);
  Check((x=2.5) and (y=1.5),'Swap single');

  s1:='hello'; s2:='world';
  Swap(s1,s2);
  Check((s1='world') and (s2='hello'),'Swap string');

  s81:='abc'; s82:='xyz';
  Swap(s81,s82);
  Check((s81='xyz') and (s82='abc'),'Swap string8');

  rec1.x:=1; rec1.y:=2;
  rec2.x:=3; rec2.y:=4;
  Swap(rec1,rec2,sizeof(rec1));
  Check((rec1.x=3) and (rec1.y=4) and (rec2.x=1) and (rec2.y=2),'Swap untyped');

  // sizes with a tail shorter than a word, larger than the old 4 KB buffer, zero, self
  for i:=0 to high(big1) do begin
    big1[i]:=byte(i);
    big2[i]:=byte(i*7+3);
  end;
  Swap(big1[1],big2[1],13); // unaligned start, word + tail
  bad:=0;
  for i:=0 to high(big1) do
    if (i>=1) and (i<=13) then begin
      if (big1[i]<>byte(i*7+3)) or (big2[i]<>byte(i)) then inc(bad);
    end else
      if (big1[i]<>byte(i)) or (big2[i]<>byte(i*7+3)) then inc(bad);
  Check(bad=0,'Swap untyped: 13 bytes from an unaligned address, neighbours intact');
  Swap(big1,big2,sizeof(big1));
  bad:=0;
  for i:=0 to high(big1) do
    if (i>=1) and (i<=13) then begin
      if (big1[i]<>byte(i)) or (big2[i]<>byte(i*7+3)) then inc(bad);
    end else
      if (big1[i]<>byte(i*7+3)) or (big2[i]<>byte(i)) then inc(bad);
  Check(bad=0,'Swap untyped: 10000 bytes (over the old 4 KB limit)');
  Swap(big1,big2,0);
  Check((big1[0]=3) and (big2[0]=0),'Swap untyped: zero size does nothing');
  Swap(big1,big1,sizeof(big1));
  Check((big1[0]=3) and (big1[9999]=byte(9999*7+3)),'Swap untyped: with itself');
  EndTest;
end;

procedure TestPow2;
begin
  StartTest('Pow2 functions');
  Check(NextPow2(1)=1,'NextPow2(1)');
  Check(NextPow2(2)=2,'NextPow2(2)');
  Check(NextPow2(3)=4,'NextPow2(3)');
  Check(NextPow2(5)=8,'NextPow2(5)');
  Check(NextPow2(100)=128,'NextPow2(100)');
  Check(NextPow2(256)=256,'NextPow2(256)');
  Check(NextPow2(257)=512,'NextPow2(257)');
  Check(NextPow2(uint64($100000000))=uint64($100000000),'NextPow2(2^32)');
  Check(NextPow2(uint64($100000001))=uint64($200000000),'NextPow2(2^32+1)');
  Check(NextPow2(uint64($8000000000000000))=uint64($8000000000000000),'NextPow2(2^63)');
  Check(NextPow2(uint64($8000000000000001))=0,'NextPow2 overflow -> 0');

  Check(Pow2(0)=1,'Pow2(0)');
  Check(Pow2(1)=2,'Pow2(1)');
  Check(Pow2(8)=256,'Pow2(8)');
  Check(Pow2(10)=1024,'Pow2(10)');
  Check(Pow2(62)=int64($4000000000000000),'Pow2(62)');
  Check(Pow2(63)=0,'Pow2(63) overflow');
  Check(Pow2(-1)=0,'Pow2(-1)');
  Check(Pow2(64)=0,'Pow2(64)');

  Check(Log2i(1)=0,'Log2i(1)');
  Check(Log2i(2)=1,'Log2i(2)');
  Check(Log2i(3)=2,'Log2i(3)');
  Check(Log2i(4)=2,'Log2i(4)');
  Check(Log2i(5)=3,'Log2i(5)');
  Check(Log2i(1024)=10,'Log2i(1024)');
  Check(Log2i(1025)=11,'Log2i(1025)');
  Check(Log2i(int64(1) shl 40)=40,'Log2i(2^40)');
  Check(Log2i((int64(1) shl 40)+1)=41,'Log2i(2^40+1)');
  EndTest;
end;

// WrapSigned: shortest signed difference on a cycle, range [-period/2, period/2)
procedure TestWrapSigned;
var
  s,s270,s360,sBig,sPeriod:single;
  d,heading,big,period:double;
  i,outside:integer;
begin
  StartTest('WrapSigned');
  Check(Abs(WrapSigned(1.0-359.0,360.0)-2)<1E-9,'heading 359 -> 1 is +2');
  Check(Abs(WrapSigned(10.0-990.0,1000.0)-20)<1E-9,'lap 990 -> 10 is +20');
  Check(WrapSigned(180.0,360.0)=-180,'+half period maps to -half');
  Check(WrapSigned(-180.0,360.0)=-180,'-half period stays');
  // ties at odd multiples of half period: all go to the same end of the range
  Check((WrapSigned(1.0,2.0)=-1) and (WrapSigned(3.0,2.0)=-1) and (WrapSigned(5.0,2.0)=-1),
    'ties 1/3/5 with period 2 all give -1');
  Check(WrapSigned(-7.0,2.0)=-1,'negative multiple');
  heading:=2*Pi*1000000+0.25; // a million accumulated turns
  Check(Abs(WrapSigned(heading,2*Pi)-0.25)<1E-6,'accumulated heading');
  d:=WrapSigned(-heading,2*Pi);
  Check(Abs(d+0.25)<1E-6,'accumulated negative heading');
  s270:=270; s360:=360;
  s:=WrapSigned(s270,s360);
  Check(s=-90,'single overload');
  outside:=0;
  for i:=-2000 to 2000 do begin
    d:=WrapSigned(i*0.37,2*Pi);
    if (d<-Pi) or (d>=Pi) then inc(outside);
  end;
  Check(outside=0,'results stay in [-Pi, Pi)');
  // huge values: the remainder is not exact any more, but must stay in range
  big:=1E18; period:=2*Pi;
  d:=WrapSigned(big,period);
  Check((d>=-period/2) and (d<period/2),'1E18 by 2*Pi stays in range');
  big:=1E17; period:=0.3;
  d:=WrapSigned(big,period);
  Check((d>=-0.15) and (d<0.15),'1E17 by 0.3 stays in range');
  big:=-1E300; period:=0.3;
  d:=WrapSigned(big,period);
  Check((d>=-0.15) and (d<0.15),'-1E300 by 0.3 stays in range');
  sBig:=1E20; sPeriod:=0.3;
  s:=WrapSigned(sBig,sPeriod);
  Check((s>=-sPeriod/2) and (s<sPeriod/2),'single 1E20 by 0.3 stays in range');
  EndTest;
end;

// Approach: move towards target by at most maxDelta, no overshoot
procedure TestApproach;
var
  v,one,zero,step:double; // typed variables: float literals would pick the single overload
  sv,st,sd:single;
  steps:integer;
begin
  StartTest('Approach');
  v:=0; one:=1; zero:=0; step:=0.3; steps:=0;
  while (v<>1) and (steps<10) do begin
    v:=Approach(v,one,step);
    inc(steps);
  end;
  Check((v=1) and (steps=4),'0 -> 1 by 0.3: 4 steps, lands exactly on target');
  Check(Abs(Approach(one,zero,step)-0.7)<1E-12,'moves down');
  Check(Approach(one,zero+5,zero)=1,'zero step does not move');
  step:=0.25;
  Check(Approach(zero,step,step)=0.25,'distance equal to step');
  Check(Approach(one,one,step)=1,'already at target');
  sv:=0; st:=-1; sd:=0.25;
  Check(Approach(sv,st,sd)=-0.25,'single overload');
  EndTest;
end;

procedure TestWrapRound;
var
  s:single;
  d:double;
begin
  StartTest('Wrap/Round');

  // Wrap
  s:=Wrap(single(2.5),single(2.0));
  Check(Abs(s-0.5)<0.001,'Wrap single above range');
  s:=Wrap(single(-0.5),single(2.0));
  Check(Abs(s-1.5)<0.001,'Wrap single below range');
  d:=Wrap(5.25,2.0);
  Check(Abs(d-1.25)<0.001,'Wrap double above range');
  d:=Wrap(-0.25,2.0);
  Check(Abs(d-1.75)<0.001,'Wrap double below range');

  // FRound / PRound / SRound (non-ambiguous values)
  Check(FRound(2.49)=2,'FRound(2.49)');
  Check(FRound(2.51)=3,'FRound(2.51)');
  Check(PRound(2.49)=2,'PRound(2.49)');
  Check(PRound(2.51)=3,'PRound(2.51)');
  Check(SRound(single(2.49))=2,'SRound(2.49)');
  Check(SRound(single(2.51))=3,'SRound(2.51)');

  // DivFloor: rounds toward -infinity, unlike div
  Check(DivFloor(130,64)=2,'DivFloor positive');
  Check(DivFloor(-128,64)=-2,'DivFloor negative exact');
  Check(DivFloor(-1,64)=-1,'DivFloor negative fraction');
  Check(DivFloor(int64(-65),int64(64))=-2,'DivFloor int64 negative');

  EndTest;
end;

procedure TestAtomicSpin;
var
  v:longint;
  lock:integer;
  p:pointer;
  a,b:integer;
begin
  StartTest('Atomic/Spin/Barrier');

  v:=0;
  Check(Atomic.Inc(v)=1,'Atomic.Inc');
  Check(v=1,'Atomic.Inc writes target');
  Check(Atomic.Dec(v)=0,'Atomic.Dec');
  Check(v=0,'Atomic.Dec writes target');
  Check(Atomic.Add(v,10)=10,'Atomic.Add');
  Check(Atomic.Sub(v,3)=7,'Atomic.Sub');
  Check(Atomic.Exchange(v,42)=7,'Atomic.Exchange returns old');
  Check(v=42,'Atomic.Exchange writes new');
  Check(Atomic.CmpExchange(v,100,42)=42,'Atomic.CmpExchange success returns old');
  Check(v=100,'Atomic.CmpExchange success writes new');
  Check(Atomic.CmpExchange(v,7,42)=100,'Atomic.CmpExchange fail returns current');
  Check(v=100,'Atomic.CmpExchange fail keeps value');
  Check(Atomic.Add(v,-30)=70,'Atomic.Add negative');
  Check(Atomic.Sub(v,-5)=75,'Atomic.Sub negative');
  Atomic.Store(v,-12);
  Check(v=-12,'Atomic.Store');
  Check(Atomic.Load(v)=-12,'Atomic.Load');

  p:=nil;
  Check(Atomic.Exchange(p,@a)=nil,'Atomic.Exchange pointer returns old');
  Check(p=@a,'Atomic.Exchange pointer writes new');
  Check(Atomic.CmpExchange(p,@b,@a)=@a,'Atomic.CmpExchange pointer success returns old');
  Check(p=@b,'Atomic.CmpExchange pointer success writes new');
  Check(Atomic.CmpExchange(p,nil,@a)=@b,'Atomic.CmpExchange pointer fail returns current');
  Check(p=@b,'Atomic.CmpExchange pointer fail keeps value');
  Atomic.Store(p,@a);
  Check(p=@a,'Atomic.Store pointer');
  Check(Atomic.Load(p)=@a,'Atomic.Load pointer');
  Atomic.Fence;
  Check(true,'Atomic.Fence callable');

  lock:=0;
  SpinLock(lock);
  Check(lock=1,'SpinLock(var) sets lock');
  SpinUnlock(lock);
  Check(lock=0,'SpinUnlock(var) clears lock');

  SpinLock;
  Check(globalSpinLock=1,'SpinLock global sets lock');
  SpinUnlock;
  Check(globalSpinLock=0,'SpinUnlock global clears lock');

  // Coverage for barrier primitive
  MemoryBarrier;
  Check(true,'MemoryBarrier callable');

  EndTest;
end;

var
  sysMessages:integer;

procedure CountSystemMessage(const msg:String8);
begin
  inc(sysMessages);
end;

procedure TestSystemPrimitives;
var
  tid:TThreadIdent;
  code:cardinal;
  desc:string;
  t0,t1:int64;
  t:int64;
  dt:double;
  saved:TSystemMessageFlags;
  savedHandler:procedure(const msg:String8);
begin
  StartTest('System primitives');

  {$IFDEF MSWINDOWS}
  Check(LineBreak=#13#10,'LineBreak is CRLF on Windows');
  {$ELSE}
  Check(LineBreak=#10,'LineBreak is LF on Unix-like systems');
  {$ENDIF}

  tid:=GetCurrentThreadID;
  Check(tid<>0,'GetCurrentThreadID non-zero');

  // Ticks/Sleep monotonicity
  t0:=CoreTime.Ticks;
  CoreTime.Sleep(5);
  t1:=CoreTime.Ticks;
  Check(t1>=t0,'CoreTime.Ticks monotonic');

  // Timer.Start/Timer.Get
  Timer.Start(t);
  CoreTime.Sleep(10);
  dt:=Timer.Get(t);
  Check(dt>=0.005,'Timer.Get(explicit) after sleep');
  Timer.Start;
  CoreTime.Sleep(10);
  dt:=Timer.Get;
  Check(dt>=0.005,'Timer.Get (global) after sleep');

  code:=GetLastErrorCode;
  desc:=GetLastErrorDesc;
  Check(desc<>'','GetLastErrorDesc non-empty');
  // code may be 0 or non-zero depending on previous API calls
  Check((code=0) or (code<>0),'GetLastErrorCode callable');

  // SystemMessage: visual test (stderr + debug output)
  Check(hasConsole,'hasConsole detected');
  saved:=systemMessageFlags;
  systemMessageFlags:=[TSystemMessageFlag.smStdErr,TSystemMessageFlag.smDebugOutput];
  SystemMessage('SystemMessage test: this should appear on stderr');
  systemMessageFlags:=saved;

  // SystemMessage: the unattended outputs are off while nobody is at the screen
  Check(TSystemMessageFlag.smMessageBox in unattendedOff,'the message box is off when unattended');
  Check(not (TSystemMessageFlag.smLog in unattendedOff),'the log stays');
  Check(not (TSystemMessageFlag.smStdErr in unattendedOff),'the console stays');
  savedHandler:=onSystemMessage;
  onSystemMessage:=CountSystemMessage;
  systemMessageFlags:=[TSystemMessageFlag.smLog];
  unattendedOff:=[TSystemMessageFlag.smLog]; // a box can't be checked: it would wait for an answer
  inc(unattendedCount);
  SystemMessage('skipped');
  Check(sysMessages=0,'an output in unattendedOff is skipped');
  dec(unattendedCount);
  SystemMessage('shown');
  Check(sysMessages=1,'and comes back when someone is there');
  unattendedOff:=[TSystemMessageFlag.smMessageBox];
  systemMessageFlags:=saved;
  onSystemMessage:=savedHandler;

  EndTest;
end;

procedure TestMemGuardedFillClear;
const
  GUARD = $CC;
type
  TGuarded = packed record
    pre:array[0..15] of byte;
    data:array[0..63] of byte;
    post:array[0..15] of byte;
  end;
var
  g:TGuarded;
  i,offs,cnt:integer;
  wOk:boolean;

  function GuardsIntact:boolean;
  var
    j:integer;
  begin
    result:=true;
    for j:=0 to high(g.pre) do
      if g.pre[j]<>GUARD then exit(false);
    for j:=0 to high(g.post) do
      if g.post[j]<>GUARD then exit(false);
  end;
begin
  StartTest('Mem Fill/Clear guards');

  FillChar(g,sizeof(g),GUARD);
  Mem.Fill(g.data[0],length(g.data),$AA);
  Check(GuardsIntact,'Mem.Fill must not touch guards');
  Check((g.data[0]=$AA) and (g.data[high(g.data)]=$AA),'Mem.Fill writes inside buffer');

  FillChar(g,sizeof(g),GUARD);
  Mem.Clear(g.data[0],length(g.data));
  Check(GuardsIntact,'Mem.Clear must not touch guards');
  for i:=0 to high(g.data) do
    if g.data[i]<>0 then begin
      Check(false,'Mem.Clear zeroes data area');
      EndTest;
      exit;
    end;
  Check(true,'Mem.Clear zeroes data area');

  FillChar(g,sizeof(g),GUARD);
  Mem.FillQ(g.data[0],length(g.data) div 8,$1122334455667788);
  Check(GuardsIntact,'Mem.FillQ must not touch guards');

  FillChar(g,sizeof(g),GUARD);
  Mem.FillF(g.data[0],length(g.data) div 4,3.5);
  Check(GuardsIntact,'Mem.FillF must not touch guards');

  // FillQ with equal halves takes the dword path
  FillChar(g,sizeof(g),GUARD);
  Mem.FillQ(g.data[0],3,uint64($ABCD1234ABCD1234));
  Check(GuardsIntact and (PUInt64(@g.data[0])^=uint64($ABCD1234ABCD1234)) and
    (PUInt64(@g.data[16])^=uint64($ABCD1234ABCD1234)) and (g.data[24]=GUARD),'Mem.FillQ equal halves');

  // FillW: every start alignment and short counts (head word, dword pairs, tail word)
  wOk:=true;
  for offs:=0 to 3 do
    for cnt:=0 to 9 do begin
      FillChar(g,sizeof(g),GUARD);
      Mem.FillW(g.data[offs],cnt,$BEEF);
      for i:=0 to high(g.data) do
        if (i>=offs) and (i<offs+cnt*2) then begin
          if g.data[i]<>((i-offs) and 1)*$BE+(1-((i-offs) and 1))*$EF then wOk:=false;
        end else
          if g.data[i]<>GUARD then wOk:=false;
      if not GuardsIntact then wOk:=false;
    end;
  Check(wOk,'Mem.FillW writes exactly count words at any alignment');

  EndTest;
end;

procedure TestBitsEdgeCases;
var
  q:uint64;
begin
  StartTest('Bits edge cases');

  // size=0 means empty field: function must not modify destination
  q:=0;
  Bits.SetBits(q,0,0,-1);
  Check(q=0,'SetBits uint64 size=0 leaves value unchanged');
  Check(Bits.GetBits(q,10,0)=0,'GetBits uint64 size=0 is zero');

  // value parameter is signed integer; pass high-bit pattern as signed literal.
  // Expected: write exactly 32 bits into high dword [63..32].
  q:=0;
  Bits.SetBits(q,32,32,-1985229329); // $89ABCDEF as signed 32-bit
  Check(Bits.GetBits(q,32,32)=$89ABCDEF,'GetBits uint64 high dword');

  // Low 32-bit field write/read roundtrip
  q:=0;
  Bits.SetBits(q,0,32,$12345678);
  Check(Bits.GetBits(q,0,32)=$12345678,'GetBits uint64 low dword');
  Check(q=uint64($0000000012345678),'SetBits uint64 low field write');

  EndTest;
end;

procedure TestToggle;
var
  b:boolean;
begin
  StartTest('Toggle');
  b:=false;
  Toggle(b);
  Check(b=true,'Toggle false->true');
  Toggle(b);
  Check(b=false,'Toggle true->false');
  EndTest;
end;

procedure TestIsNaN;
var
  v:single;
  d:double;
  nanBits:cardinal;
  nanBits64:uint64;
begin
  StartTest('IsNaN');
  // create NaN via bit manipulation to avoid FPU exception in FPC
  nanBits:=$7FC00000; // quiet NaN for single
  Move(nanBits,v,4);
  Check(IsNaN(v),'IsNaN single');
  v:=1.0;
  Check(not IsNaN(v),'not IsNaN(1.0) single');
  nanBits64:=$7FF8000000000000; // quiet NaN for double
  Move(nanBits64,d,8);
  Check(IsNaN(d),'IsNaN double');
  d:=1.0;
  Check(not IsNaN(d),'not IsNaN(1.0) double');
  EndTest;
end;

procedure TestPtrInside;
var
  buf:array[0..15] of byte;
begin
  StartTest('PtrInside');
  Check(PtrInside(@buf[5],@buf[0],16),'PtrInside inside');
  Check(not PtrInside(@buf[0],@buf[5],8),'PtrInside outside');
  Check(PtrInside(@buf[0],@buf[0],16),'PtrInside at start');
  Check(not PtrInside(@buf[15],@buf[0],15),'PtrInside at end (exclusive)');
  EndTest;
end;

procedure TestMem;
var
  buf:array[0..15] of byte;
  arrW:array[0..7] of word;
  arrD:array[0..7] of cardinal;
  arrQ:array[0..7] of uint64;
  arrF:array[0..7] of single;
  src,dst:array[0..3] of byte;
begin
  StartTest('Mem');

  // Clear + IsZero
  Mem.Fill(buf,sizeof(buf),$FF);
  Mem.Clear(buf,sizeof(buf));
  Check(Mem.IsZero(buf,sizeof(buf)),'Mem.Clear + Mem.IsZero');

  // Fill
  Mem.Fill(buf,sizeof(buf),$AA);
  Check((buf[0]=$AA) and (buf[15]=$AA),'Mem.Fill');

  // FillW
  Mem.FillW(arrW,8,$1234);
  Check((arrW[0]=$1234) and (arrW[7]=$1234),'Mem.FillW');

  // FillD
  Mem.FillD(arrD,8,$DEADBEEF);
  Check((arrD[0]=$DEADBEEF) and (arrD[7]=$DEADBEEF),'Mem.FillD');

  // FillQ
  Mem.FillQ(arrQ,8,$123456789ABCDEF0);
  Check((arrQ[0]=$123456789ABCDEF0) and (arrQ[7]=$123456789ABCDEF0),'Mem.FillQ');

  // FillF
  Mem.FillF(arrF,8,3.14);
  Check((Abs(arrF[0]-3.14)<0.001) and (Abs(arrF[7]-3.14)<0.001),'Mem.FillF');

  // Shift forward
  Mem.Clear(buf,sizeof(buf));
  buf[0]:=$AA; buf[1]:=$BB;
  Mem.Shift(buf,16,2);
  Check((buf[2]=$AA) and (buf[3]=$BB),'Mem.Shift forward');

  // Shift backward
  Mem.Clear(buf,sizeof(buf));
  buf[4]:=$CC; buf[5]:=$DD;
  Mem.Shift(buf,16,-2);
  Check((buf[2]=$CC) and (buf[3]=$DD),'Mem.Shift backward');

  // Copy
  src[0]:=$11; src[1]:=$22; src[2]:=$33; src[3]:=$44;
  Mem.Clear(dst,sizeof(dst));
  Mem.Copy(src,dst,4);
  Check((dst[0]=$11) and (dst[3]=$44),'Mem.Copy');

  // Equal
  Check(Mem.Equal(src,dst,4),'Mem.Equal identical');
  dst[2]:=$FF;
  Check(not Mem.Equal(src,dst,4),'Mem.Equal different');
  Check(Mem.Equal(src,dst,2),'Mem.Equal partial match');
  Check(Mem.Equal(src,src,0),'Mem.Equal zero size');

  EndTest;
end;

procedure TestMemUnaligned;
const
  GUARD_BYTE = $CC;  // guard pattern
  TEST_VALUE = $DEADBEEF;
  DATA_SIZE = 512;  // 512 bytes = 128 dwords max
  BUFFER_SIZE = 16 + DATA_SIZE + 16;  // guardPre + data + guardPost
type
  TGuardedBuffer = packed record
    guardPre:array[0..15] of byte;   // guard before
    data:array[0..DATA_SIZE-1] of byte;  // actual data
    guardPost:array[0..15] of byte;  // guard after
  end;
var
  bufStorage:array[0..BUFFER_SIZE+31] of byte; // extra space for alignment
  buf:^TGuardedBuffer;
  p:PByte;
  pData:PCardinal;
  offset,i,countIdx,count:integer;
  failed:boolean;
  src:array[0..31] of byte;
  counts:array[0..6] of integer;

  function CheckGuards(const msg:string):boolean;
  var j:integer;
  begin
    result:=true;
    // check pre-guard
    for j:=0 to 15 do
      if buf^.guardPre[j]<>GUARD_BYTE then begin
        writeln('  GUARD VIOLATION (pre): offset ',j,' = $',IntToHex(buf^.guardPre[j],2),' at ',msg);
        result:=false;
      end;
    // check post-guard
    for j:=0 to 15 do
      if buf^.guardPost[j]<>GUARD_BYTE then begin
        writeln('  GUARD VIOLATION (post): offset ',j,' = $',IntToHex(buf^.guardPost[j],2),' at ',msg);
        result:=false;
      end;
  end;

begin
  StartTest('Mem unaligned with guards');

  // align buffer to 16-byte boundary
  buf:=Pointer(AlignUp(UIntPtr(@bufStorage[0]),16));

  // debug output
  writeln('  bufStorage addr: ',Conv.ToStr(@bufStorage[0]));
  writeln('  bufStorage size: ',Length(bufStorage));
  writeln('  buf addr: ',Conv.ToStr(buf));
  writeln('  BUFFER_SIZE: ',BUFFER_SIZE);

  // verify alignment is valid (buf must fit inside bufStorage)
  if (UIntPtr(buf)<UIntPtr(@bufStorage[0])) or
     (UIntPtr(buf)+BUFFER_SIZE>UIntPtr(@bufStorage[0])+UIntPtr(Length(bufStorage))) then begin
    writeln('  ERROR: Buffer outside storage bounds!');
    Check(false,'Buffer alignment error');
    exit;
  end;

  // Test FillD with different sizes and alignments
  counts[0]:=16; counts[1]:=17; counts[2]:=20; counts[3]:=32;
  counts[4]:=48; counts[5]:=63; counts[6]:=64;

  for countIdx:=0 to High(counts) do begin
    count:=counts[countIdx];

    for offset:=0 to 15 do begin
      // skip if data won't fit
      if offset+count*4>DATA_SIZE then
        continue;

      // initialize guards
      FillChar(buf^,BUFFER_SIZE,GUARD_BYTE);

      // get pointer with specific offset into data area
      p:=@buf^.data[offset];
      pData:=PCardinal(p);

      try
        // fill count dwords at offset
        Mem.FillD(pData^,count,TEST_VALUE);
      except
        on e:Exception do begin
          writeln;
          writeln('  EXCEPTION! count=',count,' offset=',offset);
          writeln('  Exception: ',ExceptionMsg(e));
          raise;
        end;
      end;
  
      // verify data was written correctly
      failed:=false;
      for i:=0 to count-1 do
        if PCardinal(UIntPtr(pData)+UIntPtr(i*4))^<>TEST_VALUE then begin
          writeln('  DATA ERROR at count=',count,' offset=',offset,' dword=',i);
          failed:=true;
        end;

      // check guards weren't overwritten
      if not CheckGuards('FillD count='+IntToStr(count)+' offset='+IntToStr(offset)) then
        failed:=true;

      if failed then begin
        Check(false,'FillD failed at count='+IntToStr(count)+' offset='+IntToStr(offset));
        break;
      end;
    end;

    if failed then break;
  end;

  if not failed then
    Check(true,'FillD passed all tests (counts: 16-64, offsets: 0-15)');

  // test FillW with different alignments
  failed:=false;
  for offset:=0 to 15 do begin
    FillChar(buf^,BUFFER_SIZE,GUARD_BYTE);
    p:=@buf^.data[offset];

    // fill 16 words (32 bytes) at offset
    Mem.FillW(PWord(p)^,16,$BEEF);

    // verify data
    for i:=0 to 15 do
      if PWord(UIntPtr(p)+UIntPtr(i*2))^<>$BEEF then begin
        writeln('  DATA ERROR FillW at offset ',offset,', word ',i);
        failed:=true;
      end;

    if not CheckGuards('FillW offset '+IntToStr(offset)) then
      failed:=true;

    if failed then begin
      Check(false,'FillW failed at offset '+IntToStr(offset));
      break;
    end;
  end;

  if not failed then
    Check(true,'FillW passed all alignment tests');

  // test Copy with different alignments
  failed:=false;
  for offset:=0 to 7 do begin
    FillChar(buf^,BUFFER_SIZE,GUARD_BYTE);

    // prepare source with pattern
    for i:=0 to 31 do
      src[i]:=byte(i+$10);

    p:=@buf^.data[offset];
    Mem.Copy(src,p^,32);

    // verify copied data
    for i:=0 to 31 do
      if PByte(UIntPtr(p)+UIntPtr(i))^<>byte(i+$10) then begin
        writeln('  DATA ERROR Copy at offset ',offset,', byte ',i);
        failed:=true;
      end;

    if not CheckGuards('Copy offset '+IntToStr(offset)) then
      failed:=true;

    if failed then begin
      Check(false,'Copy failed at offset '+IntToStr(offset));
      break;
    end;
  end;

  if not failed then
    Check(true,'Copy passed all alignment tests');

  EndTest;
end;

procedure TestBitsSwapWords;
begin
  StartTest('Bits.SwapWords');
  Check(Bits.SwapWords($00010002)=$00020001,'SwapWords($00010002)');
  Check(Bits.SwapWords($FFFF0000)=$0000FFFF,'SwapWords($FFFF0000)');
  Check(Bits.SwapWords($00000000)=$00000000,'SwapWords(0)');
  Check(Bits.SwapWords($FFFFFFFF)=$FFFFFFFF,'SwapWords($FFFFFFFF)');
  Check(Bits.SwapWords($12345678)=$56781234,'SwapWords($12345678)');
  Check(Bits.SwapWords($00FF0000)=$000000FF,'SwapWords($00FF0000)');
  EndTest;
end;

procedure TestBits;
var
  v:cardinal;
  b:byte;
  w:word;
  q:uint64;
begin
  StartTest('Bits');

  // HasAll
  Check(Bits.HasAll(cardinal($FF),cardinal($0F)),'Bits.HasAll($FF,$0F)');
  Check(not Bits.HasAll(cardinal($F0),cardinal($0F)),'not Bits.HasAll($F0,$0F)');
  Check(Bits.HasAll(cardinal($FF),cardinal($FF)),'Bits.HasAll($FF,$FF)');

  // HasAny
  Check(Bits.HasAny(cardinal($F0),cardinal($10)),'Bits.HasAny($F0,$10)');
  Check(not Bits.HasAny(cardinal($F0),cardinal($0F)),'not Bits.HasAny($F0,$0F)');
  Check(Bits.HasAny(cardinal($FF),cardinal($01)),'Bits.HasAny($FF,$01)');

  // SetFlag/Clear cardinal
  v:=0;
  Bits.SetFlag(v,$0F);
  Check(v=$0F,'Bits.SetFlag cardinal');
  Bits.SetFlag(v,$F0);
  Check(v=$FF,'Bits.SetFlag cardinal second');
  Bits.Clear(v,$0F);
  Check(v=$F0,'Bits.Clear cardinal');

  // SetFlag/Clear byte
  b:=0;
  Bits.SetFlag(b,$0F);
  Check(b=$0F,'Bits.SetFlag byte');
  Bits.Clear(b,$05);
  Check(b=$0A,'Bits.Clear byte');

  // SetFlag/Clear word
  w:=0;
  Bits.SetFlag(w,$00FF);
  Check(w=$00FF,'Bits.SetFlag word');
  Bits.Clear(w,$000F);
  Check(w=$00F0,'Bits.Clear word');

  // SetFlag/Clear uint64 (need explicit uint64() cast in FPC)
  q:=0;
  Bits.SetFlag(q,uint64($FF00000000000000));
  Check(q=uint64($FF00000000000000),'Bits.SetFlag uint64');
  Bits.Clear(q,uint64($0F00000000000000));
  Check(q=uint64($F000000000000000),'Bits.Clear uint64');

  // Modify
  v:=$00;
  Bits.Modify(v,$0F,true);
  Check(v=$0F,'Bits.Modify set');
  Bits.Modify(v,$0F,false);
  Check(v=$00,'Bits.Modify clear');
  Bits.Modify(v,$FF,true);
  Bits.Modify(v,$0F,false);
  Check(v=$F0,'Bits.Modify partial clear');

  // Get/SetBit cardinal
  v:=0;
  Check(not Bits.Get(v,0),'Bits.Get(0,0)');
  Bits.SetBit(v,0);
  Check(Bits.Get(v,0),'Bits.Get after SetBit');
  Check(v=1,'v=1 after SetBit(0)');
  Bits.SetBit(v,7);
  Check(v=$81,'v=$81 after SetBit(7)');
  Bits.SetBit(v,0,false);
  Check(v=$80,'v=$80 after SetBit(0,false)');

  // SetBit byte
  b:=0;
  Bits.SetBit(b,0);
  Bits.SetBit(b,7);
  Check(b=$81,'SetBit byte');

  // SetBit word
  w:=0;
  Bits.SetBit(w,0);
  Bits.SetBit(w,15);
  Check(w=$8001,'SetBit word');

  // SetBit uint64
  q:=0;
  Bits.SetBit(q,0);
  Bits.SetBit(q,63);
  Check(q=uint64($8000000000000001),'SetBit uint64');

  // SetBits should mask value to field size
  v:=0;
  Bits.SetBits(v,4,4,$FF);
  Check(v=$F0,'Bits.SetBits cardinal masks value');
  Check(Bits.GetBits(v,4,4)=$F,'Bits.GetBits cardinal after masked set');

  b:=0;
  Bits.SetBits(b,1,3,$FF);
  Check(b=$0E,'Bits.SetBits byte masks value');

  w:=0;
  Bits.SetBits(w,8,4,$AB);
  Check(w=$0B00,'Bits.SetBits word masks value');

  q:=0;
  Bits.SetBits(q,60,4,$FF);
  Check(q=uint64($F000000000000000),'Bits.SetBits uint64 masks value');

  EndTest;
end;

procedure TestSortScope;
var
  arr:array of TSortRec;
begin
  StartTest('Sort');
  SetLength(arr,5);
  arr[0].i:=5;  arr[0].f:=2.0;  arr[0].d:=20.0; arr[0].s:='beta';
  arr[1].i:=1;  arr[1].f:=-1.0; arr[1].d:=10.0; arr[1].s:='delta';
  arr[2].i:=3;  arr[2].f:=5.5;  arr[2].d:=15.0; arr[2].s:='alpha';
  arr[3].i:=3;  arr[3].f:=0.0;  arr[3].d:=12.0; arr[3].s:='gamma';
  arr[4].i:=-7; arr[4].f:=1.25; arr[4].d:=-3.0; arr[4].s:='epsilon';

  Sort.ByInt(arr[0],SizeOf(TSortRec),length(arr),0,true);
  Check(arr[0].i=-7,'ByInt asc first');
  Check(arr[4].i=5,'ByInt asc last');

  Sort.ByInt(arr[0],SizeOf(TSortRec),length(arr),0,false);
  Check(arr[0].i=5,'ByInt desc first');
  Check(arr[4].i=-7,'ByInt desc last');

  Sort.ByFloat(arr[0],SizeOf(TSortRec),length(arr),SizeOf(integer),true);
  Check(Abs(arr[0].f+1.0)<0.0001,'ByFloat asc first');
  Check(Abs(arr[4].f-5.5)<0.0001,'ByFloat asc last');

  Sort.ByDouble(arr[0],SizeOf(TSortRec),length(arr),SizeOf(integer)+SizeOf(single),false);
  Check(Abs(arr[0].d-20.0)<0.0001,'ByDouble desc first');
  Check(Abs(arr[4].d+3.0)<0.0001,'ByDouble desc last');

  Sort.ByStr(arr[0],SizeOf(TSortRec),length(arr),SizeOf(integer)+SizeOf(single)+SizeOf(double),true);
  Check(arr[0].s='alpha','ByStr asc first');
  Check(arr[4].s='gamma','ByStr asc last');

  // edge: itemCount<2 should be no-op
  Sort.ByInt(arr[0],SizeOf(TSortRec),1,0,true);
  Check(true,'ByInt one-item no-op');
  EndTest;
end;

procedure TestAlignment;
var
  p:pointer;
begin
  StartTest('Alignment');
  // AlignUp UIntPtr
  Check(AlignUp(UIntPtr(0),16)=0,'AlignUp(0,16)');
  Check(AlignUp(UIntPtr(1),16)=16,'AlignUp(1,16)');
  Check(AlignUp(UIntPtr(15),16)=16,'AlignUp(15,16)');
  Check(AlignUp(UIntPtr(16),16)=16,'AlignUp(16,16)');
  Check(AlignUp(UIntPtr(17),16)=32,'AlignUp(17,16)');

  // AlignDown UIntPtr
  Check(AlignDown(UIntPtr(0),16)=0,'AlignDown(0,16)');
  Check(AlignDown(UIntPtr(15),16)=0,'AlignDown(15,16)');
  Check(AlignDown(UIntPtr(16),16)=16,'AlignDown(16,16)');
  Check(AlignDown(UIntPtr(31),16)=16,'AlignDown(31,16)');

  // IsAligned UIntPtr
  Check(IsAligned(UIntPtr(0),16),'IsAligned(0,16)');
  Check(IsAligned(UIntPtr(16),16),'IsAligned(16,16)');
  Check(not IsAligned(UIntPtr(1),16),'not IsAligned(1,16)');
  Check(not IsAligned(UIntPtr(15),16),'not IsAligned(15,16)');

  // pointer versions
  p:=pointer(UIntPtr(100));
  Check(IsAligned(AlignUp(p,16),16),'AlignUp pointer is aligned');
  Check(IsAligned(AlignDown(p,16),16),'AlignDown pointer is aligned');

  EndTest;
end;

procedure TestCPU;
begin
  StartTest('CPU');
  // just verify cpu record is populated (on x86/x64)
  {$IF Defined(CPUX64) or Defined(CPUx86_64) or Defined(CPUx86)}
  Check(cpuFeatures.version<>0,'cpu.version populated');
  Check(cpuFeatures.flags1<>0,'cpu.flags1 populated');
  // modern CPUs should have at least SSE2
  Check(cpuFeatures.SSE,'cpu.SSE');
  Check(cpuFeatures.SSE2,'cpu.SSE2');
  {$ELSE}
  // on non-x86 platforms, just check the record exists
  Check(cpuFeatures.version=0,'cpu.version zero on non-x86');
  {$IFEND}
  EndTest;
end;

procedure TestHalf;
var
  h,back:half;
  f:single;
  i:integer;

  procedure Encode(v:single;expected:word;const msg:string);
  var
    encoded:half;
  begin
    encoded:=v;
    Check(encoded.value=expected,msg);
  end;

  procedure Decode(code:word;expected:cardinal;const msg:string);
  var
    source:half;
    v:single;
    bits:cardinal absolute v;
  begin
    source.value:=code;
    v:=source;
    Check(bits=expected,msg);
  end;

begin
  StartTest('half');
  Encode(1,$3C00,'one');
  Encode(-2.5,$C100,'negative');
  Encode(38912,$78C0,'HDR peak after exposure adjustment');
  Encode(65504,$7BFF,'max finite');
  Encode(-65504,$FBFF,'negative max finite');
  Encode(65520,$7C00,'overflow tie');
  Encode(-311296,$FC00,'negative overflow');
  Encode(1+1/2048,$3C00,'tie to even down');
  Encode(1+3/2048,$3C02,'tie to even up');
  Encode(2-1/2048,$4000,'carry to next exponent');
  Encode(1/33554432,0,'underflow tie');
  Encode(3/33554432,2,'subnormal tie');
  Encode(2047/33554432,$0400,'round up to min normal');
  Decode($8000,$80000000,'negative zero');
  Decode($0001,$33800000,'min subnormal');
  Decode($03FF,$387FC000,'max subnormal');
  Decode($0400,$38800000,'min normal');
  Decode($7BFF,$477FE000,'max finite');
  Decode($FC00,$FF800000,'negative infinity');
  Decode($7E00,$7FC00000,'quiet NaN');

  // Every binary16 value is exactly representable in binary32. A signaling
  // NaN may become quiet during conversion.
  for i:=0 to $FFFF do begin
    h.value:=i;
    f:=h;
    back:=f;
    if back.value=i then continue;
    if ((i and $7FFF)>$7C00) and (back.value=(i or $0200)) then continue;
    Check(false,'round trip $'+IntToHex(i,4));
    break;
  end;
  EndTest;
end;

function StackCallerInner:pointer;
begin
  result:=Stack.Caller;
end;

function IntrinsicCaller:pointer;
begin
  {$IFDEF FPC}
  result:=get_caller_addr(get_frame);
  {$ELSE}
  result:=System.ReturnAddress;
  {$ENDIF}
end;

procedure TestStackCaller;
var
  addrAPI,addrIntrinsic:pointer;
begin
  StartTest('Stack.Caller');

  addrAPI:=StackCallerInner;
  addrIntrinsic:=IntrinsicCaller;
  writeln;

  // test API version
  writeln('  Stack.Caller (API) returned: ',IntToHex(UIntPtr(addrAPI),12));
  Check(addrAPI<>nil,'Stack.Caller should return non-nil');

  // test intrinsic version
  writeln('  Intrinsic caller returned: ',IntToHex(UIntPtr(addrIntrinsic),12));
  Check(addrIntrinsic<>nil,'Intrinsic caller should return non-nil');

  // compare addresses
  writeln('  API vs Intrinsic diff: ',IntPtr(addrAPI)-IntPtr(addrIntrinsic),' bytes');
  writeln('  Real caller: ',IntToHex(UIntPtr(@TestStackCaller),12));

  EndTest;
end;


function CaptureStack(out stackTrace:TCallStack):integer;
begin
  result:=Stack.Trace(stackTrace,0);
end;

procedure TestStackTrace;
var
  stackTrace:TCallStack;
  count,i:integer;
begin
  StartTest('Stack.Trace');

  // capture stack
  count:=CaptureStack(stackTrace);
  writeln('  Stack.Trace captured ',count,' frames:');
  for i:=0 to count-1 do
    writeln('    [',i,'] ',IntToHex(UIntPtr(stackTrace[i]),12));

  writeln('  Real proc: ',IntToHex(UIntPtr(@TestStackTrace),12),' -> ',IntToHex(UIntPtr(@CaptureStack),12));

  Check(count>0,'Stack.Trace should capture at least 1 frame');
  Check(stackTrace[0]<>nil,'First frame should be non-nil');

  // capture with skip
  count:=Stack.Trace(stackTrace,1);
  writeln('  Stack.Trace(skip=1) captured ',count,' frames');
  Check(count>=0,'Stack.Trace with skip should not fail');

  EndTest;
end;

procedure RaiseTestError;
begin
  raise EError.Create('Test error message');
end;

procedure TestException;
var
  msg:string;
  hasStack:boolean;
begin
  StartTest('EBaseException stack trace');
  // Test checks that EBaseException captures stack trace using Stack.Trace

  try
    writeln;
    Writeln('My address: ', IntToHex(UIntPtr(@TestException),12));
    RaiseTestError;
    Check(false,'Exception should be raised');
  except
    on e:EError do begin
      msg:=e.Message;
      writeln('  Exception message: ',msg);
      
      // check if message contains stack trace (format: [addr1->addr2->...] message)
      hasStack:=(Pos('[',msg)=1) and (Pos(']',msg)>1);
      Check(hasStack,'Exception message should contain stack trace');
      
      if hasStack then
        writeln('  Stack trace found in exception message');
    end;
  end;

  EndTest;
end;

procedure TestExceptionMsg;
var
  msg:string;
  hasStack,hasAddr:boolean;
begin
  StartTest('ExceptionMsg function');
  writeln;
  // test with EBaseException
  try
    raise EError.Create('Test error');
  except
    on e:EError do begin
      msg:=ExceptionMsg(e);
      writeln('  EError message: ',msg);
      hasStack:=(Pos('[',msg)=1) and (Pos(']',msg)>1);
      Check(hasStack,'ExceptionMsg should return message with stack trace for EBaseException');
    end;
  end;

  // test with regular Exception
  try
    raise Exception.Create('Regular exception');
  except
    on e:Exception do begin
      msg:=ExceptionMsg(e);
      writeln('  Regular exception: ',msg);
      hasAddr:=(Pos('[',msg)=1) and (Pos(']',msg)>1);
      Check(hasAddr,'ExceptionMsg should add address to regular Exception');
    end;
  end;

  EndTest;
end;

procedure TestTime;
var
  dtNow,dtUTC:TDateTime;
  stamp:string;
  diff:double;
begin
  StartTest('Time');
  writeln;
  // Test Time.Now
  dtNow:=Time.Now;
  Check(dtNow>0,'Time.Now should return valid datetime');
  writeln('  Time.Now: ',DateTimeToStr(dtNow));

  // Test Time.UTC
  dtUTC:=Time.UTC;
  Check(dtUTC>0,'Time.UTC should return valid datetime');
  writeln('  Time.UTC: ',DateTimeToStr(dtUTC));

  // Check that Now and UTC are reasonably close (within 24 hours)
  diff:=Abs(dtNow-dtUTC);
  Check(diff<1.0,'Time.Now and Time.UTC should be within 24 hours');

  // Test Time.Stamp
  stamp:=Time.Stamp;
  Check(Length(stamp)=12,'Time.Stamp should be 12 chars (HH:MM:SS.mmm)');
  Check(stamp[3]=':','Time.Stamp char 3 should be ":"');
  Check(stamp[6]=':','Time.Stamp char 6 should be ":"');
  Check(stamp[9]='.','Time.Stamp char 9 should be "."');
  writeln('  Time.Stamp: ',stamp);

  EndTest;
end;

procedure TestTimeOverride;
var
  tMs,tUs:int64;
  tSec:double;
begin
  StartTest('Time override');
  {$IFDEF TIME_OVERRIDE}
  try
    CoreTime.Override(1234567890123);
    tUs:=CoreTime.TicksUs;
    tMs:=CoreTime.Ticks;
    tSec:=CoreTime.TicksSec;
    Check(tUs=1234567890123,'TicksUs uses override');
    Check(tMs=1234567890,'Ticks uses override converted to ms');
    Check(Abs(tSec-1234567.890123)<0.000001,'TicksSec uses override converted to sec');

    CoreTime.Override(5000);
    Check(CoreTime.TicksUs=5000,'TicksUs follows updated override');
    Check(CoreTime.Ticks=5,'Ticks follows updated override');
  finally
    CoreTime.Override(0);
  end;
  {$ELSE}
  Check(true,'TIME_OVERRIDE not enabled');
  {$ENDIF}
  EndTest;
end;

// TStepClock: whole steps of 1/rate s from elapsed microseconds, exact in integers
procedure TestStepClock;
const
  TOTAL_US=3000001; // 2880.00096 steps at 960 Hz
var
  a,b:TStepClock;
  rnd:TRandom;
  left,frame:int64;
  i,stepsA,stepsB,outside:integer;
begin
  StartTest('TStepClock');
  // the same time in different frame splits: the same steps and fraction
  a.Init(960);
  b.Init(960);
  rnd.Init(12345);
  stepsA:=0; stepsB:=0; outside:=0;
  left:=TOTAL_US;
  while left>0 do begin
    frame:=Min(left,rnd.Range(1,40000));
    inc(stepsA,a.Advance(frame));
    if (a.Alpha<0) or (a.Alpha>=1) then inc(outside);
    dec(left,frame);
  end;
  left:=TOTAL_US;
  while left>0 do begin
    frame:=Min(left,16667);
    inc(stepsB,b.Advance(frame));
    dec(left,frame);
  end;
  Check((stepsA=2880) and (stepsB=2880),'960 Hz: 3.000001 s gives 2880 steps in any split');
  Check(a.Alpha=b.Alpha,'the same fraction in any split');
  Check(Abs(a.Alpha-0.00096)<1E-12,'the fraction is exact');
  Check((a.total=2880) and (b.total=2880),'total counts the steps');
  Check(outside=0,'Alpha stays in [0,1)');
  Check(Abs(a.StepTime-1/960)<1E-15,'StepTime'); // x87: the constant is extended

  // a rate that does not divide a second in microseconds: 1 us frames
  a.Init(7);
  stepsA:=0;
  for i:=1 to 1000000 do inc(stepsA,a.Advance(1));
  Check((stepsA=7) and (a.Alpha=0),'7 Hz: a million 1 us frames give exactly 7 steps');

  // negative time, stalls, Reset
  a.Init(960);
  a.Advance(1500);
  Check((a.Advance(-5000)=0) and (Abs(a.Alpha-0.44)<1E-12),'negative time counts as 0');
  a.Reset;
  Check(a.Alpha=0,'Reset drops the fraction');
  Check(a.Advance(5000000)=96,'a stall is cut to maxElapsedUs (100 ms = 96 steps)');
  a.Init(960,0);
  Check(a.Advance(5000000)=4800,'maxElapsedUs=0: no limit');
  Check(a.total=4800,'Init resets total');

  {$IFDEF TIME_OVERRIDE}
  try
    a.Init(960);
    CoreTime.Override(1000);
    Check(a.Tick=0,'the first Tick gives 0');
    CoreTime.Override(1000+1042); // 1042 us = 1.00032 steps
    Check(a.Tick=1,'Tick advances by the time since the previous one');
    a.Reset;
    CoreTime.Override(9000000);
    Check(a.Tick=0,'the first Tick after Reset gives 0: a pause is not caught up');
  finally
    CoreTime.Override(0);
  end;
  {$ENDIF}
  EndTest;
end;

procedure TestTicksResolution;
const
  SAMPLE_TIME_US=50000;
var
  deadlineUs,prevTicks,curTicks,minStep:int64;
begin
  StartTest('Time.Ticks resolution');
  minStep:=High(int64);
  deadlineUs:=CoreTime.TicksUs+SAMPLE_TIME_US;
  prevTicks:=CoreTime.Ticks;
  repeat
    curTicks:=CoreTime.Ticks;
    if curTicks>prevTicks then begin
      if curTicks-prevTicks<minStep then
        minStep:=curTicks-prevTicks;
      prevTicks:=curTicks;
    end;
  until (minStep<=5) or (CoreTime.TicksUs>=deadlineUs);
  Check(minStep<=5,'Ticks granularity must be at most 5 ms (best observed step: '+
    IntToStr(minStep)+' ms)');
  EndTest;
end;


// SetupStorageDirs turns an application name into folder paths, so the name must not
// carry characters the filesystem reserves (a window caption easily does - see appName)
procedure TestStorageDirs;
begin
  StartTest('Storage dirs');
  try
    SetupStorageDirs('Apus Engine: Advanced Texturing');
    Check(Pos('Apus Engine_ Advanced Texturing',LogDir)>0,'reserved character is replaced in the folder name');
    Check(Pos(':',Copy(LogDir,3,length(LogDir)))=0,'no reserved character is left in the path');
    SetupStorageDirs('PlainName');
    Check(Pos('PlainName',AppDataDir)>0,'a valid name is used as is');
    Check(Pos('PlainName',TempDir)>0,'all the storage dirs share the name');
    SetupStorageDirs('  Trailing dots... ');
    Check(Pos('Trailing dots'+PathDelim,LogDir)>0,'trailing dots and spaces are dropped');
  finally
    SetupStorageDirs(''); // restore the exe-name-based defaults
  end;
  EndTest;
end;

// Env: the process data in UTF-8. On Windows a variable set through the UTF-16 API must
// come back with the characters the ANSI code page can't encode, and the storage dirs
// built from it must keep them.
procedure TestEnv;
{$IFDEF MSWINDOWS}
var
  value,saved:String8;
{$ENDIF}
begin
  StartTest('Env');
  Check(Env.ParamStr(0)=Env.ExeName,'ParamStr(0) is the executable');
  Check(Pos('TestCore',ExtractFileName(Env.ExeName))=1,'ExeName names this program');
  Check(Env.ParamStr(-1)='','ParamStr below range is empty');
  Check(Env.ParamStr(Env.ParamCount+1)='','ParamStr above range is empty');
  Check(Env.GetVar('APUS_TEST_NOT_SET_VARIABLE')='','an unset variable is empty');
  {$IFDEF MSWINDOWS}
  value:='C:\Профиль Ω 日本';
  SetEnvironmentVariableW('APUS_TEST_ENV',PWideChar(UnicodeString(value)));
  Check(Env.GetVar('APUS_TEST_ENV')=value,'non-ANSI characters survive');
  saved:=Env.GetVar('APPDATA');
  try
    SetEnvironmentVariableW('APPDATA',PWideChar(UnicodeString(value)));
    SetupStorageDirs('Test');
    Check(Pos(value+'\Test\',AppDataDir)=1,'AppDataDir keeps non-ANSI characters');
  finally
    SetEnvironmentVariableW('APPDATA',PWideChar(UnicodeString(saved)));
    SetupStorageDirs('');
  end;
  {$ELSE}
  Check(Env.GetVar('PATH')<>'','PATH is set');
  {$ENDIF}
  EndTest;
end;

// TRandom: PCG32 reference output, reproducibility, ranges and distribution moments.
// Statistical checks use a fixed seed, so they are deterministic.
procedure TestRandom;
const
  N=100000;
  // pcg32-demo: pcg32_srandom_r(rng,42,54)
  reference:array[0..5] of cardinal=($A15C02B7,$7B47F409,$BA1D3330,$83D2F293,$BFA4784B,$CBED606E);
var
  r,r2:TRandom;
  i,v,hits,minV,maxV:integer;
  ok,sameStream:boolean;
  seen:array[0..9] of boolean;
  f,maxF,sum,sum2,a:double;
begin
  StartTest('TRandom');
  r.Init(42,54);
  ok:=true;
  for i:=0 to High(reference) do
    if r.Next<>reference[i] then ok:=false;
  Check(ok,'PCG32 reference sequence');

  r.Init(7); r2.Init(7);
  ok:=true;
  for i:=1 to 100 do
    if r.Next<>r2.Next then ok:=false;
  Check(ok,'same seed gives the same sequence');

  r.Init(7,1); r2.Init(7,2);
  sameStream:=true;
  for i:=1 to 10 do
    if r.Next<>r2.Next then sameStream:=false;
  Check(not sameStream,'another stream gives another sequence');

  r.InitUnique; r2.InitUnique;
  Check(r.Next<>r2.Next,'InitUnique calls differ');

  r.Init(1);
  FillChar(seen,SizeOf(seen),0);
  ok:=true;
  for i:=1 to N do begin
    v:=r.Int(10);
    if (v<0) or (v>9) then ok:=false
      else seen[v]:=true;
  end;
  for i:=0 to 9 do
    if not seen[i] then ok:=false;
  Check(ok,'Int(10) stays in [0..9] and hits every value');

  minV:=MaxInt; maxV:=-MaxInt;
  for i:=1 to N do begin
    v:=r.Range(-3,3);
    if v<minV then minV:=v;
    if v>maxV then maxV:=v;
  end;
  Check((minV=-3) and (maxV=3),'Range(-3,3) covers exactly [-3..3]');
  minV:=0; maxV:=0;
  for i:=1 to 1000 do begin
    v:=r.Range(Low(integer),High(integer));
    if v<minV then minV:=v;
    if v>maxV then maxV:=v;
  end;
  Check((minV<-MaxInt div 2) and (maxV>MaxInt div 2),'Range over the whole integer range');

  maxF:=0; sum:=0; ok:=true;
  for i:=1 to N do begin
    f:=r.Float;
    if f<0 then ok:=false;
    if f>maxF then maxF:=f;
    sum:=sum+f;
  end;
  Check(ok and (maxF<1),'Float is in [0..1)');
  Check(Abs(sum/N-0.5)<0.01,'Float mean is 0.5');

  ok:=true; hits:=0;
  for i:=1 to N do begin
    if r.Chance(0) or not r.Chance(1) then ok:=false;
    if r.Chance(0.3) then inc(hits);
  end;
  Check(ok,'Chance(0) is never, Chance(1) is always');
  Check(Abs(hits/N-0.3)<0.01,'Chance(0.3) frequency');

  ok:=true; hits:=0;
  for i:=1 to N do begin
    if r.Round(2.0)<>2 then ok:=false;
    v:=r.Round(-1.25);
    if v=-1 then inc(hits)
      else if v<>-2 then ok:=false;
  end;
  Check(ok,'Round gives floor or ceil');
  Check(Abs(hits/N-0.75)<0.01,'Round(-1.25) is -1 with probability 0.75');

  sum:=0; sum2:=0;
  for i:=1 to N do begin
    f:=r.Normal;
    sum:=sum+f; sum2:=sum2+f*f;
  end;
  Check(Abs(sum/N)<0.02,'Normal mean is 0');
  Check(Abs(sum2/N-1)<0.03,'Normal variance is 1');

  r.Init(5); a:=r.Normal;
  r.Init(5);
  Check(r.Normal=a,'Init drops the stored second Normal value');

  sum:=0;
  for i:=1 to N do sum:=sum+r.Exp(2);
  Check(Abs(sum/N-2)<0.05,'Exp(2) mean is 2');

  sum:=0; sum2:=0;
  for i:=1 to N do begin
    f:=r.Sum(6);
    sum:=sum+f; sum2:=sum2+f*f;
  end;
  Check((Abs(sum/N)<0.02) and (Abs(sum2/N-1)<0.03),'Sum(6) has mean 0 and variance 1');
  EndTest;
end;

begin
  try
    TestMinMax;
    TestMinMaxCornerCases;
    TestClamp;
    TestLerp;
    TestWrapSigned;
    TestApproach;
    TestSwap;
    TestPow2;
    TestWrapRound;
    TestToggle;
    TestIsNaN;
    TestPtrInside;
    TestMem;
    TestMemGuardedFillClear;
    TestMemUnaligned;
    TestBits;
    TestSortScope;
    TestBitsSwapWords;
    TestBitsEdgeCases;
    TestAtomicSpin;
    TestAlignment;
    TestCPU;
    TestHalf;
    TestStackCaller;
    TestStackTrace;
    TestException;
    TestExceptionMsg;
    TestTime;
    TestTimeOverride;
    TestStepClock;
    TestTicksResolution;
    TestStorageDirs;
    TestEnv;
    TestRandom;
    TestSystemPrimitives;

    writeln;
    if testsFailed=0 then
      writeln('All ',testsTotal,' tests passed!')
    else begin
      writeln(testsFailed,' of ',testsTotal,' tests FAILED');
      ExitCode:=1;
    end;
  except
    on e:Exception do begin
      writeln;
      writeln('TEST FAILED! Error: ',ExceptionMsg(e));
      ExitCode:=255;
    end;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
