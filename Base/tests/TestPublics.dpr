{$APPTYPE CONSOLE}
program TestPublics;
uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  SysUtils,
  Apus.Core,
  Apus.Strings,
  Apus.Publics;

{$INCLUDE Test.inc}

var
  vWidth,vRadius,vLater,vSlot,vDummy,vPlain:single;
  vBool:boolean;
  vInt:integer;
  dirty,boolDirty:boolean;

function Described(const name:String8):boolean;
var
  sa:Strings8;
  i:integer;
begin
  sa:=ListDescribedVars;
  for i:=0 to high(sa) do
    if sa[i]=name then exit(true);
  result:=false;
end;

function Raises(const name,value:String8):boolean;
begin
  result:=false;
  try
    SetPublicValue(name,value);
  except
    on EWarning do result:=true;
  end;
end;

procedure TestEvalText;
var
  text:String8;
begin
  StartTest('Expression results and diagnostics');
  Check(TryEvalStr('2+3',text) and (text='5'),'numeric expression');
  Check(TryEvalStr('"Error evaluating test"',text) and (text='Error evaluating test'),'literal diagnostic text');
  Check(not TryEvalStr('MissingName',text),'unknown variable');
  Check(text.StartsWith('Error evaluating MissingName:'),'diagnostic returned');
  Check(EvalStr('MissingName').StartsWith('Error evaluating MissingName:'),'legacy diagnostic');
  EndTest;
end;

procedure TestFindAfterRepublish;
var
  vc:TVarClass;
begin
  StartTest('FindVar after republish');
  // a freed slot keeps its old name: lookup must not stop at it
  PublishVar(@vSlot,'SlotVar',TVarTypeSingle); // as a statement: the result is ignored
  PublishVar(@vDummy,'DummyVar',TVarTypeSingle);
  UnpublishVar(@vSlot);
  UnpublishVar(@vDummy);
  PublishVar(@vLater,'SlotVar',TVarTypeSingle);
  Check(FindVar('slotvar',vc)=@vLater,'found the new address');
  Check(vc=TVarTypeSingle,'class');
  Check(FindVar('DummyVar',vc)=nil,'unpublished name is not found');
  UnpublishVar(@vLater);
  EndTest;
end;

procedure TestChainedDescription;
var
  info:TVarInfo;
begin
  StartTest('Description at publication');
  PublishVar(@vWidth,'ShadowNearWidth',TVarTypeSingle)
    .Group('Render/Shadows').Caption('Near cascade width').Units('m')
    .Hint('Width of the near cascade').Range(4,80,0.5).Limits(2,80);
  Check(GetVarInfo('shadownearwidth',info),'found case-insensitively');
  Check(info.name='ShadowNearWidth','original name');
  Check(info.group='Render/Shadows','group');
  Check(info.caption='Near cascade width','caption');
  Check(info.units='m','units');
  Check(info.hint='Width of the near cascade','hint');
  Check(info.HasRange and (info.minValue=4) and (info.maxValue=80) and (info.step=0.5),'range');
  Check(info.scale=TVarScale.Linear,'linear scale');
  Check(info.flags=[],'no flags');
  Check(info.changed=nil,'no changed flag');
  Check(Described('ShadowNearWidth'),'listed');
  EndTest;
end;

procedure TestLaterDescription;
var
  info:TVarInfo;
  vc:TVarClass;
begin
  StartTest('Description before and after publication');
  DescribeVar('LaterVar');
  Check(Described('LaterVar'),'listed before any setter');
  Check(GetVarInfo('LaterVar',info) and not info.HasRange,'no range by default');
  DescribeVar('LaterVar').Group('A/B').LogRange(0.01,100);
  PublishVar(@vLater,'LaterVar',TVarTypeSingle);
  Check(GetVarInfo('LaterVar',info) and (info.group='A/B'),'kept after publication');
  Check(info.scale=TVarScale.Log,'log scale');
  // redescribe: later calls override
  DescribeVar('latervar').Caption('Later').CubicRange(-5,5).ReadOnly.ApplyOnRelease;
  Check(GetVarInfo('LaterVar',info),'found');
  Check((info.caption='Later') and (info.group='A/B'),'override keeps other fields');
  Check((info.scale=TVarScale.Cubic) and (info.minValue=-5) and (info.maxValue=5),'cubic range');
  Check(info.flags=[TVarInfoFlag.ReadOnly,TVarInfoFlag.ApplyOnRelease],'flags set');
  DescribeVar('LaterVar').ReadOnly(false);
  Check(GetVarInfo('LaterVar',info) and (info.flags=[TVarInfoFlag.ApplyOnRelease]),'flag cleared');
  Check(info.name='LaterVar','first given name is kept');
  // the description survives unpublishing
  UnpublishVar(@vLater);
  Check(FindVar('LaterVar',vc)=nil,'unpublished');
  Check(GetVarInfo('LaterVar',info) and (info.caption='Later'),'description kept');
  Check(not GetVarInfo('NoSuchVar',info),'unknown name');
  EndTest;
end;

procedure TestSetPublicValue;
var
  vc:TVarClass;
  p:pointer;
begin
  StartTest('SetPublicValue and changed flags');
  // two variables share one flag
  DescribeVar('ShadowNearWidth').Changed(@dirty);
  PublishVar(@vRadius,'ShadowNearRadius',TVarTypeSingle).Changed(@dirty);
  PublishVar(@vBool,'BoolVar',TVarTypeBool).Changed(@boolDirty);
  PublishVar(@vPlain,'PlainVar',TVarTypeSingle);
  dirty:=false; boolDirty:=false;
  dirty:=false;
  vWidth:=10;
  try
    SetPublicValue('ShadowNearWidth','100');
    Check(false,'above upper limit');
  except
    on e:EWarning do Check((vWidth=10) and not dirty,'refused without a write');
  end;
  SetPublicValue('ShadowNearWidth','14');
  Check(vWidth=14,'value written');
  Check(dirty,'flag set');
  Check(not boolDirty,'other flag untouched');
  dirty:=false;
  SetPublicValue('shadownearradius','2.5');
  Check((vRadius=2.5) and dirty,'shared flag');
  // bad value: the old value and the flag stay
  vBool:=true; boolDirty:=false;
  Check(Raises('BoolVar','maybe'),'bad value raises EWarning');
  Check(vBool and not boolDirty,'value and flag unchanged');
  SetPublicValue('BoolVar','off');
  Check(not vBool and boolDirty,'bool written');
  // undescribed variable
  SetPublicValue('PlainVar','3');
  Check(vPlain=3,'undescribed variable written');
  Check(Raises('NoSuchVar','1'),'unknown name raises EWarning');
  // address overload (the console finds the variable itself)
  dirty:=false;
  p:=FindVar('ShadowNearRadius',vc);
  SetPublicValue(p,vc,'1');
  Check((vRadius=1) and dirty,'address overload sets the flag');
  // a described publication without a flag
  PublishVar(@vInt,'IntVar',TVarTypeInteger).Group('G');
  SetPublicValue('IntVar','7');
  Check(vInt=7,'no flag, value written');
  EndTest;
end;

begin
  try
    TestEvalText;
    TestFindAfterRepublish;
    TestChainedDescription;
    TestLaterDescription;
    TestSetPublicValue;

    writeln;
    if testsFailed=0 then
      writeln('All ',testsTotal,' tests passed!')
    else begin
      writeln(testsFailed,' of ',testsTotal,' tests FAILED');
      ExitCode:=1;
    end;
  except
    on e:Exception do begin
      writeln('Error: ',e.Message);
      ExitCode:=255;
    end;
  end;
  if IsDebuggerPresent then readln;
end.
