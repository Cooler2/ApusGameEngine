// TUISlider: the value <-> track position mapping of the three scales, step and rounding;
// the mouse (press on the track or the knob, drag, Shift for the fine mode, release) and the
// keys, with onChanging/onChange. The mouse is simulated by calling the handlers directly.
{$APPTYPE CONSOLE}
program TestUISlider;
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  SysUtils,
  Apus.Core,
  Apus.Publics,
  Apus.Engine.API,
  Apus.Engine.Keys,
  Apus.Engine.Window,
  Apus.Engine.Scene,
  Apus.Engine.UITypes,
  Apus.Engine.UIWidgets;

{$I ..\Base\tests\Test.inc}

type
  TCounter=class
    changing,changed:integer;
    lastValue:single;
    procedure OnChanging(sender:TUISlider);
    procedure OnChange(sender:TUISlider);
    procedure Reset;
  end;

var
  scene:TGameScene;
  wnd:TWindow;
  root:TUIElement;
  counter:TCounter;
  baseX,baseY:integer; // the slider's screen origin

procedure TCounter.OnChanging(sender:TUISlider);
 begin
  inc(changing);
  lastValue:=sender.value;
 end;

procedure TCounter.OnChange(sender:TUISlider);
 begin
  inc(changed);
  lastValue:=sender.value;
 end;

procedure TCounter.Reset;
 begin
  changing:=0; changed:=0;
 end;

function Near(a,b:single;eps:single=0.0001):boolean;
 begin
  result:=abs(a-b)<=eps;
 end;

function NewSlider(minValue,maxValue,stepValue:single;scale:TVarScale):TUISlider;
 begin
  result:=TUISlider.Create(108,20,nil,'').Setup(minValue,maxValue,stepValue,scale);
 end;

procedure TestLinear;
 var
  s:TUISlider;
 begin
  StartTest('Linear scale');
  s:=NewSlider(0,10,0,TVarScale.Linear);
  Check(Near(s.PosToValue(0.25),2.5),'continuous value');
  Check(Near(s.ValueToPos(7.5),0.75),'position of a value');
  Check((s.ValueToPos(20)=1) and (s.ValueToPos(-1)=0),'position is clamped');
  Check((s.PosToValue(-1)=0) and (s.PosToValue(2)=10),'value is within the range');
  s.step:=0.5;
  Check(Near(s.PosToValue(0.33),3.5),'step 0.5: 3.3 -> 3.5');
  s.step:=3;
  Check(Near(s.PosToValue(1),9),'step 3: the last multiple below max');
  s.Setup(-5,5,0.1);
  Check(Near(s.PosToValue(0.123),-3.8),'step counted from a negative min');
  s.Setup(1,1);
  Check((s.ValueToPos(1)=0) and (s.PosToValue(0.5)=1),'empty range');
  s.Free;
  EndTest;
 end;

procedure TestLog;
 var
  s:TUISlider;
 begin
  StartTest('Log scale');
  s:=NewSlider(0.01,100,0,TVarScale.Log);
  Check(Near(s.PosToValue(0.5),1),'middle of 0.01..100 is 1: '+FloatToStr(s.PosToValue(0.5)));
  Check(Near(s.PosToValue(0.25),0.1),'quarter is 0.1');
  Check(Near(s.ValueToPos(10),0.75),'position of 10');
  Check(Near(s.PosToValue(0.3),0.158,0.000001),'3 significant digits: '+FloatToStr(s.PosToValue(0.3)));
  Check((s.PosToValue(0)=s.min) and (s.PosToValue(1)=s.max),'ends are exact');
  Check(s.ValueToPos(-5)=0,'non-positive value is at the start');
  s.Setup(1,1000,1,TVarScale.Log);
  Check(s.PosToValue(0.5)=32,'step 1: integer value: '+FloatToStr(s.PosToValue(0.5)));
  s.Setup(0,10,0,TVarScale.Log);
  Check(Near(s.PosToValue(0.5),5),'min<=0: works as linear');
  s.Free;
  EndTest;
 end;

procedure TestCubic;
 var
  s:TUISlider;
 begin
  StartTest('Cubic scale');
  s:=NewSlider(-8,8,0,TVarScale.Cubic);
  Check(Near(s.PosToValue(0.5),0),'middle of -8..8 is 0');
  Check(Near(s.PosToValue(0.75),1),'0.75 -> 1: '+FloatToStr(s.PosToValue(0.75)));
  Check(Near(s.ValueToPos(-1),0.25),'position of -1');
  Check(s.PosToValue(1)=8,'end is exact');
  Check(Near(s.PosToValue(0.6),0.064,0.000001),'0.6 -> 0.064: '+FloatToStr(s.PosToValue(0.6)));
  s.Setup(1,27,0,TVarScale.Cubic);
  Check(Near(s.PosToValue(0.5),8),'positive range 1..27: middle is 8');
  s.Free;
  EndTest;
 end;

function NewSceneSlider:TUISlider;
 var
  r:TRect;
 begin
  result:=TUISlider.Create(108,20,root,'slider').Setup(0,10);
  result.onChanging:=counter.OnChanging;
  result.onChange:=counter.OnChange;
  r:=result.GetPosOnScreen;
  baseX:=r.Left; baseY:=r.Top;
  Check(r.Width=108,'slider is 108 px wide on screen: '+IntToStr(r.Width));
 end;

procedure Press(x:integer);
 begin
  curMouseX:=baseX+x; curMouseY:=baseY+10;
  root.children[0].onMouseButtons(1,true);
 end;

procedure MoveTo(x:integer);
 var
  e:TUIElement;
 begin
  curMouseX:=baseX+x; curMouseY:=baseY+10;
  e:=root.children[0];
  e.onMouseMove;
 end;

procedure Release;
 begin
  root.children[0].onMouseButtons(1,false);
 end;

// knobWidth 8 without a drawer: the track of knob centers is x=4..104, 100 px
procedure TestMouse;
 var
  s:TUISlider;
 begin
  StartTest('Mouse');
  s:=NewSceneSlider;
  counter.Reset;
  Press(54);
  Check((hooked=s) and s.IsDragging,'press captures the mouse');
  Check(Near(s.value,5) and (counter.changing=1),'press on the track: the knob jumps there');
  MoveTo(79);
  Check(Near(s.value,7.5) and (counter.changing=2),'drag');
  MoveTo(300);
  Check((s.value=10) and (counter.changed=0),'beyond the end: max, no onChange yet');
  Release;
  Check((hooked=nil) and (counter.changed=1) and (counter.lastValue=10),'release: onChange');

  counter.Reset;
  Press(102); // on the knob at 104: keeps the grab point
  Check((s.value=10) and (counter.changing=0),'press on the knob keeps the value');
  MoveTo(52);
  Check(Near(s.value,5),'the grab offset is kept: '+FloatToStr(s.value));
  Release;
  Check(counter.changed=1,'onChange');

  counter.Reset;
  Press(54);
  Release;
  Check((counter.changing=0) and (counter.changed=0),'click on the knob changes nothing');

  counter.Reset;
  Press(54);
  wnd.shiftState:=sscShift;
  MoveTo(154);
  Check(Near(s.value,6),'Shift: 100 px move 10x finer: '+FloatToStr(s.value));
  wnd.shiftState:=0;
  MoveTo(164);
  Check(Near(s.value,7),'Shift released: no jump: '+FloatToStr(s.value));
  Release;
  Check(counter.changed=1,'one onChange for the whole drag');

  counter.Reset;
  s.value:=20;
  Check((s.value=20) and (s.ValueToPos(s.value)=1),'value from code is not clamped');
  Press(104);
  Release;
  Check((s.value=20) and (counter.changed=0),'click on the pinned knob keeps it');
  Check(counter.changing=0,'and no events');

  counter.Reset;
  s.value:=5;
  Press(54);
  s.onLostFocus;
  Check((hooked=nil) and (counter.changed=0),'focus loss ends the drag');
  Press(54);
  MoveTo(64);
  s.onLostFocus;
  Check((hooked=nil) and (counter.changed=1),'focus loss after a change: onChange');

  counter.Reset;
  s.flags.enabled:=false;
  Press(10);
  Check((hooked=nil) and (counter.changing=0),'disabled slider ignores the mouse');
  s.flags.enabled:=true;

  s.Free;
  EndTest;
 end;

procedure TestKeys;
 var
  s:TUISlider;
  key:byte;
 begin
  StartTest('Keys');
  s:=NewSceneSlider;
  counter.Reset;
  s.value:=5;
  Check(not s.onKey(ord(TKey.Right),true,0),'Right is consumed');
  Check(Near(s.value,5.1) and (counter.changing=1) and (counter.changed=1),'no step: 1% of the track');
  s.step:=1;
  s.value:=5;
  s.onKey(ord(TKey.Left),true,0);
  Check(s.value=4,'Left: one step');
  s.onKey(ord(TKey.Home),true,0);
  Check(s.value=0,'Home: min');
  counter.Reset;
  Check(not s.onKey(ord(TKey.Left),true,0),'Left at min is consumed');
  Check(counter.changing=0,'but changes nothing');
  s.onKey(ord(TKey.EndKey),true,0);
  Check(s.value=10,'End: max');
  key:=ord(TKey.Up);
  Check(s.onKey(key,true,0),'other keys pass');
  s.Setup(1,1000,1,TVarScale.Log);
  s.value:=1;
  s.onKey(ord(TKey.Right),true,0);
  Check(s.value=2,'Log with step: 1% rounds back, so one step: '+FloatToStr(s.value));
  s.Free;
  EndTest;
 end;

begin
  counter:=TCounter.Create;
  {$IFDEF FPC}{$WARN 4046 OFF}{$ELSE}{$WARN CONSTRUCTING_ABSTRACT OFF}{$ENDIF} // constructing a class with abstract methods: they are never called here
  wnd:=TWindow.Create('SliderWnd');
  scene:=TGameScene.Create(false);
  {$IFDEF FPC}{$WARN 4046 ON}{$ELSE}{$WARN CONSTRUCTING_ABSTRACT ON}{$ENDIF}
  scene.name:='SliderScene';
  scene.ownerWindow:=pointer(wnd);
  root:=TUIElement.Create(800,600,nil,'root');
  root.ownerScene:=scene;

  TestLinear;
  TestLog;
  TestCubic;
  TestMouse;
  TestKeys;

  root.Free;
  wnd.Free;
  counter.Free;
  writeln;
  if testsFailed=0 then
    writeln('All tests passed ('+IntToStr(testsTotal)+')')
  else begin
    writeln('FAILED: '+IntToStr(testsFailed)+' of '+IntToStr(testsTotal));
    ExitCode:=1;
  end;
  if IsDebuggerPresent then begin
    writeln('Press [ENTER] to exit');
    readln;
  end;
end.
