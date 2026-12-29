// Public variables
// Copyright (C) 2014 Apus Software. Author: Ivan Polyacov (ivan@apus-software.com)
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)
{$I defines.inc}
unit Apus.Publics;
interface
 uses Apus.Core;
 type
  // Such a class handles all variables of one specific type
  // (one variable type does not necessarily correspond to one language type)
  TVarClass=class of TVarType;
  TVarClassStruct=class of TVarTypeStruct;
  // Simple data type (a regular variable of some type)
  TVarType=class
   // Write a value (from a string) to the variable
   class procedure SetValue(variable:pointer;v:String8); virtual; abstract;
   // Read the variable value as a string
   class function GetValue(variable:pointer):String8; virtual;
  end;

  // Enumerated type - takes one of several possible values
  TVarTypeEnum=class(TVarType)
   // returns the list of possible values (comma-separated)
   class function ListValues:String8; virtual;
  end;

  // Structured data type - contains fields
  TVarTypeStruct=class(TVarType)
   // Read the variable value as a string
   class function GetValue(variable:pointer):String8; override;
   // Check whether a field with the given name exists (returns the type class and the address of the value itself)
   class function GetField(variable:pointer;fieldName:String8;out varClass:TVarClass):pointer; virtual;
   // Return the list of all fields (comma-separated)
   class function ListFields:String8; virtual;
   // Fields of this particular variable, when they depend on its value (default: ListFields)
   class function ListFieldsOf(variable:pointer):String8; virtual;
  end;

  // List type, syntax: name[index] where index is string (may be integer)
  TVarTypeList=class(TVarType)
   // Read the variable value as a string
   class function GetValue(variable:pointer):String8; override;
   // Check whether a field with the given name exists (returns the type class and the address of the value itself)
   class function GetField(variable:pointer;index:String8;out varClass:TVarClass):pointer; virtual;
   // Returns list of indices (integer or strings, in any readable form)
   class function ListIndices:String8; virtual;
  end;

  TVarTypeInteger=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeCardinal=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeSingle=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeBool=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeString=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeString8=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeWideString=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeString32=class(TVarType)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  // NativeInt variable (pointer-sized)
  TVarTypeNativeInt=class(TVarTypeInteger)
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarTypeARGB=class(TVarTypeCardinal)
  end;

  TVarTypeRect=class(TVarTypeStruct)
   class function GetField(variable:pointer;fieldName:String8;out varClass:TVarClass):pointer; override;
   class function ListFields:String8; override;
  end;

  TVarTypeRect2s=class(TVarTypeStruct)
   class function GetField(variable:pointer;fieldName:String8;out varClass:TVarClass):pointer; override;
   class function ListFields:String8; override;
   class procedure SetValue(variable:pointer;v:String8); override;
   class function GetValue(variable:pointer):String8; override;
  end;

  TVarFunc=function(name:String8):double; // function that returns a variable value by name (for Eval)
  TFunction=function(params:String8;tag:integer;context:pointer;contextClass:TVarClassStruct):double; // arbitrary function (context is passed for use in Eval)

  // Published variable
  TPublishedVariable=record
   addr:pointer;         // pointer to variable (nil - empty)
   name,lowname:String8; // variable name (original and lowercase)
   varClass:TVarClass;   // type class reference
   next:integer;         // index of the next variable with the same hash value, or next free item
  end;

  // Published constant
  TPublishedConstant=record
   name,lowname,value:String8;
  end;

  {$SCOPEDENUMS ON}
  TVarInfoFlag=(ReadOnly,        // computed diagnostics: shown as a label, not edited
                ApplyOnRelease); // a slider writes on release, an edit box on Enter
  // Slider scale of a range
  TVarScale=(Linear, // position ~ value, with an optional step
             Log,    // position ~ ln(value): equal travel - equal ratio; 0<min<max
             Cubic); // position ~ cbrt(value): fine near zero, any sign
  {$SCOPEDENUMS OFF}
  TVarInfoFlags=set of TVarInfoFlag;

  // Tuning description of a published variable: how the debug tuner shows and edits it.
  // Stored by name, independently of the publication: it may be set before PublishVar
  // and survives UnpublishVar.
  TVarInfo=record
   name:String8;      // as first described
   group:String8;     // section path, '/'-separated: 'Render/Shadows'
   caption:String8;   // display name; '' - the published name
   hint:String8;      // meaning and consequences of a change
   units:String8;     // shown next to the value: 'm', 'texels'
   minValue,maxValue:single; // slider range; minValue>=maxValue - no range (edit box)
   lowerLimit,upperLimit:double; // inclusive write limits when lowerLimit<upperLimit
   step:single;       // Linear: value step, 0 - none; Log/Cubic: unused (3 significant digits)
   scale:TVarScale;
   flags:TVarInfoFlags;
   changed:PBoolean;  // owner's flag set by every write through SetPublicValue; nil - none
   function HasRange:boolean; inline;
  end;

  // Chained setters of a variable description. Each call updates the stored description
  // under the Publics lock; the variable does not have to be published yet.
  TVarRef=record
   name:String8; // as given
   function Group(const path:String8):TVarRef;
   function Caption(const st:String8):TVarRef;
   function Hint(const st:String8):TVarRef;
   function Units(const st:String8):TVarRef;
   // Reject out-of-range numeric writes from the console and tuner, independently of Range.
   function Limits(low,high:double):TVarRef;
   // Linear slider range
   function Range(minValue,maxValue:single;step:single=0):TVarRef;
   // Logarithmic slider range; 0<minValue<maxValue
   function LogRange(minValue,maxValue:single):TVarRef;
   // Cubic slider range: fine control near zero, values of any sign
   function CubicRange(minValue,maxValue:single):TVarRef;
   function ReadOnly(value:boolean=true):TVarRef;
   function ApplyOnRelease(value:boolean=true):TVarRef;
   // Owner's flag: set to true after every write through SetPublicValue. Several
   // variables may share one flag. The owner clears it when it applies the change.
   function Changed(flag:PBoolean):TVarRef;
  end;

 var
  // global array of publically available variables
  publicVars:array of TPublishedVariable;
  publicConsts:array of TPublishedConstant; // Sorted by name!

 // Main routines
 // Publish a variable; the result describes it for the tuner (may be ignored)
 function PublishVar(variable:pointer;name:String8;vtype:TVarClass):TVarRef;
 procedure UnpublishVar(variable:pointer); // needed when objects are deleted (keeps the description)
 procedure PublishConst(name:String8;value:String8);
 procedure UnpublishConst(name:String8);
 procedure PublishFunction(name:String8;f:TFunction;tag:integer=0); // e.g. f=sin(x): PublishFunction('sin',f);
 function FindVar(name:String8;out varClass:TVarClass;context:pointer=nil;contextClass:TVarClassStruct=nil):pointer;
 function FindConstValue(name:String8):String8;
 // Get index of a published constant (in publicConsts)
 function FindConst(name:String8):integer;

 // Evaluate an expression (the expression consists of arithmetic operations, parentheses, constants and variables)
 // VarFunc is used to get variable values; if nil, the published variables mechanism is used
 function EvalFloat(expression:String8;VarFunc:TVarFunc=nil;context:pointer=nil;contextClass:TVarClassStruct=nil):double;

 // TryEvalStr returns the value on success or a diagnostic on failure.
 // EvalStr returns the same text without reporting which case it was.
 function TryEvalStr(expression:String8;out text:String8;VarFunc:TVarFunc=nil;context:pointer=nil;contextClass:TVarClassStruct=nil):boolean;
 function EvalStr(expression:String8;VarFunc:TVarFunc=nil;context:pointer=nil;contextClass:TVarClassStruct=nil):String8;

 function IsStringExpression(expression:String8;context:pointer=nil;contextClass:TVarClassStruct=nil):boolean;

 // TUNING DESCRIPTIONS
 // -------------------
 // Describe (or redescribe) a variable by name, before or after it is published
 function DescribeVar(const name:String8):TVarRef;
 // Copy of the description; false - the name is not described
 function GetVarInfo(const name:String8;out info:TVarInfo):boolean;
 // Names of all described variables (published or not), a snapshot
 function ListDescribedVars:Strings8;

 // Write a published variable by name as the console does: SetValue, then the changed
 // flag of its description. Raises EWarning on an unknown name or a bad value.
 procedure SetPublicValue(const name,value:String8); overload;
 // Same for a variable already found (FindVar): the flag is set when the address
 // belongs to a described publication
 procedure SetPublicValue(variable:pointer;varClass:TVarClass;const value:String8); overload;

implementation
 uses SysUtils, Math, Types,
  Apus.Geom2D,
  Apus.Conv,
  Apus.Log,
  Apus.Threads,
  Apus.Strings;
 type
  TPublicFunction=record
   name:String8;
   f:TFunction;
   tag:integer; // allows to use one generalized implementation for multiple functions
  end;

 var
  crSection:TLock; // used to access global variables

  publicVarHash:array[0..63] of integer;
  lastFreeItem:integer; // index of the last "hole" (-1 - none)
  functions:array of TPublicFunction; // the list is kept sorted!

  // Tuning descriptions, sorted by lowercase name (varInfoKeys[i] is the key of varInfos[i])
  varInfos:array of TVarInfo;
  varInfoKeys:array of String8;

 function ValidIdentifier(name:String8):boolean;
  var
   i:integer;
  begin
   if name='' then begin
    result:=false; exit;
   end;
   if name[1] in ['0'..'9'] then begin
    result:=false; exit;
   end;
   result:=true;
   for i:=1 to length(name) do
    if not (name[i] in ['A'..'Z','a'..'z','0'..'9','_','\']) then begin
     result:=false; exit;
    end;
  end;

 // Checks whether the expression is a function call, and if so - returns the function and replaces the argument with the function argument
 // If not - returns nil, the argument is not changed
 function IsFunction(var expression:String8;out tag:integer):TFunction;
  var
   name:String8;
   i,p:integer;
  begin
   result:=nil;
   if expression[length(expression)]<>')' then exit;
   p:=pos('(',expression);
   if p=0 then exit;
   name:=copy(expression,1,p-1).ToLower;
   for i:=0 to high(functions) do
    if functions[i].name=name then begin
     result:=functions[i].f;
     tag:=functions[i].tag;
     expression:=copy(expression,p+1,length(expression)-p-1);
    end;
  end;

 function EvalFloat(expression:String8;VarFunc:TVarFunc=nil;context:pointer=nil;contextClass:TVarClassStruct=nil):double;
  var
   i,d,tag:integer;
   v1,v2:double;
   fl:boolean;
   v:pointer;
   vc:TVarClass;
   f:TFunction;
   st,right:String8;
   oper:AnsiChar;
  begin
   expression:=expression.Trim;
   if length(expression)=0 then begin
    result:=0; exit;
   end;
   // Scan for comparison-type operations
   d:=0;
   for i:=length(expression) downto 2 do begin
    if expression[i]=')' then inc(d);
    if expression[i]='(' then dec(d);
    if (d=0) and (expression[i] in ['<','>','=']) then begin
     right:=copy(expression,i+1,length(expression));
     if IsStringExpression(right) then begin
      right:=EvalStr(right);
      if (expression[i]='>') and (expression[i-1]='<') then begin
       st:=copy(expression,1,i-2);
       oper:='!';
      end else begin
       st:=copy(expression,1,i-1);
       oper:=expression[i];
      end;
      st:=EvalStr(st,varFunc,context,contextClass);
      if oper='=' then result:=byte(st=right) else
      if oper='!' then result:=byte(st<>right) else
      if oper='<' then result:=byte(st<right) else
      if oper='>' then result:=byte(st>right);
      exit;
     end else begin
      v2:=EvalFloat(right,varFunc,context,contextClass);
      if (expression[i]='>') and (expression[i-1]='<') then begin
       v1:=EvalFloat(copy(expression,1,i-2),varFunc,context,contextClass);
       result:=byte(v1<>v2);
       exit;
      end else
       v1:=EvalFloat(copy(expression,1,i-1),varFunc,context,contextClass);
      if expression[i]='=' then result:=byte(v1=v2) else
      if expression[i]='<' then result:=byte(v1<v2) else
      if expression[i]='>' then result:=byte(v1>v2);
      exit;
     end;
    end;
   end;
   // Scan for addition-type operations
   d:=0;
   for i:=length(expression) downto 2 do begin
    if expression[i]=')' then inc(d);
    if expression[i]='(' then dec(d);
    if (d=0) and (expression[i] in ['+','-']) then begin
     if (expression[i]='-') and (expression[i-1] in ['*','/']) then continue; // unary minus, not subtraction
     v1:=EvalFloat(copy(expression,1,i-1),varFunc,context,contextClass);
     v2:=EvalFloat(copy(expression,i+1,length(expression)),varFunc,context,contextClass);
     if expression[i]='+' then result:=v1+v2
       else result:=v1-v2;
     exit;
    end;
   end;
   // Scan for multiplication-type operations
   d:=0;
   for i:=length(expression) downto 2 do begin
    if expression[i]=')' then inc(d);
    if expression[i]='(' then dec(d);
    if (d=0) and (expression[i] in ['*','/']) then begin
     v1:=EvalFloat(copy(expression,1,i-1),varFunc,context,contextClass);
     v2:=EvalFloat(copy(expression,i+1,length(expression)),varFunc,context,contextClass);
     if expression[i]='*' then result:=v1*v2
       else begin
        if v2<>0 then result:=v1/v2
         else result:=NaN;
       end;
     exit;
    end;
   end;
   // Expand parentheses
   if (expression[1]='(') and (expression[length(expression)]=')') then begin
    result:=EvalFloat(copy(expression,2,length(expression)-2),VarFunc,context,contextClass);
    exit;
   end;
   // Constant, variable or function
   if expression[1]='$' then begin
    // Hex constant
    result:=Conv.HexToInt(expression);
    exit;
   end;
   fl:=true;
   for i:=1 to length(expression) do
    if not (expression[i] in ['-','0'..'9','.']) then begin
     fl:=false; break;
    end;
   if fl then begin
    // Numeric constant
    d:=pos('.',expression);
    if d=0 then begin
     // integer
     result:=Conv.ToInt(expression);
    end else begin
     // manual parsing to avoid problems with '.' as a separator
     v1:=Conv.ToInt(copy(expression,1,d-1));
     v2:=0;
     for i:=length(expression) downto d+1 do
      v2:=v2/10+(byte(expression[i])-$30);
     if v1<0 then result:=v1-v2/10
      else result:=v1+v2/10;
     if (v1=0) and (expression[1]='-') then result:=-result;
    end;
   end else begin
    // variable or constant
    fl:=false;
    if expression[1]='-' then begin // unary minus
     delete(expression,1,1);
     fl:=true;
    end;
    result:=NaN;
    st:=FindConstValue(expression);
    if st<>'' then result:=Conv.ToFloat(st)
    else begin
     f:=IsFunction(expression,tag);
     if @f<>nil then begin
      result:=f(expression,tag,context,contextClass);
     end else begin
      if @varFunc<>nil then
       result:=VarFunc(expression)
      else begin
       v:=FindVar(expression,vc,context,contextClass);
       if v<>nil then begin
        if vc=TVarTypeBool then
         result:=byte(PBoolean(v^))
        else begin
         st:=vc.GetValue(v);
         if st.StartsWith('$') then result:=StrToInt64(st)
          else result:=Conv.ToFloat(st);
        end;
       end;
      end;
     end;
    end;
    if fl and not Math.IsNaN(result) then result:=-result;
   end;
   if Math.IsNAN(result) then raise EWarning.Create('Invalid expression: '+expression);
  end;

 function IsStringConstant(expression:String8):boolean;
  begin
   if (length(expression)>=2) and
      (expression.StartsWith('"')) and (expression.EndsWith('"')) then exit(true);
   result:=false;
  end;

 function TryEvalStr(expression:String8;out text:String8;varFunc:TVarFunc;context:pointer;contextClass:TVarClassStruct):boolean;
  var
   n:integer;
   cls:TVarClass;
   v:pointer;
  begin
   result:=true;
   try
    if IsStringConstant(expression) then begin
     text:=copy(expression,2,length(expression)-2);
     exit;
    end;
    n:=FindConst(expression);
    if n>=0 then begin
     text:=publicConsts[n].value;
     exit;
    end;
    v:=FindVar(expression,cls,context,contextClass);
    if v<>nil then text:=cls.GetValue(v)
     else text:=FloatToStr(EvalFloat(expression,varFunc,context,contextClass));
   except
    on e:Exception do begin
     result:=false;
     text:='Error evaluating '+expression+': '+ExceptionMsg(e);
    end;
   end;
  end;

 function EvalStr(expression:String8;varFunc:TVarFunc=nil;context:pointer=nil;contextClass:TVarClassStruct=nil):String8;
  begin
   TryEvalStr(expression,result,varFunc,context,contextClass);
  end;

 function IsStringExpression(expression:String8;context:pointer=nil;contextClass:TVarClassStruct=nil):boolean;
  var
   n:integer;
   cls:TVarClass;
   v:pointer;
  begin
   result:=false;
   if IsStringConstant(expression) then exit(true);
   n:=FindConst(expression);
   if n>=0 then exit(true);

   v:=FindVar(expression,cls,context,contextClass);
   if (v<>nil) and (cls.ClassNameIs('TVarTypeString') or
    cls.ClassNameIs('TVarTypeString8') or
    cls.ClassNameIs('TVarTypeWideString'))  then exit(true);
  end;

 procedure PublishFunction(name:String8;f:TFunction;tag:integer=0);
  var
   n:integer;
  begin
   ASSERT(ValidIdentifier(name),name+'is not a valid function name!');
   ASSERT(@f<>nil);
   name:=name.ToLower;
   crSection.Enter;
   try
    n:=length(functions);
    SetLength(functions,n+1);
    while (n>0) and (functions[n-1].name>name) do begin
     functions[n]:=functions[n-1];
     dec(n);
    end;
    functions[n].name:=name;
    functions[n].f:=f;
    functions[n].tag:=tag;
   finally
    crSection.Leave;
   end;
  end;

 function NameHash(st:String8):integer; inline;
  var
   l:integer;
  begin
   l:=length(st);
   result:=(byte(st[1])+l+byte(st[l])) and 63;
  end;

 function PublishVar(variable:pointer;name:String8;vtype:TVarClass):TVarRef;
  var
   n,h:integer;
   lowname:String8;
  begin
   result.name:=name;
   ASSERT(variable<>nil);
   ASSERT(ValidIdentifier(name),name+' is not a valid identifier');
   lowname:=name.ToLower;
   h:=NameHash(lowname);
   crSection.Enter;
   try
    if lastFreeItem>=0 then begin
     n:=lastFreeItem;
     lastFreeItem:=publicVars[n].next;
    end else begin
     n:=length(publicVars);
     SetLength(publicVars,n+1);
    end;
    publicVars[n].name:=name;
    publicVars[n].lowname:=lowname;
    publicVars[n].varClass:=vtype;
    publicVars[n].addr:=variable;
    publicVars[n].next:=publicVarHash[h];
    publicVarHash[h]:=n;
   finally
    crSection.Leave;
   end;
  end;

 procedure UnpublishVar(variable:pointer);
  var
   i,n,h,m:integer;
  begin
   crSection.Enter;
   try
    n:=length(publicVars)-1;
    for i:=0 to n do
     if publicVars[i].addr=variable then begin
      // delete the element
      h:=NameHash(publicVars[i].lowname);
      publicVars[i].addr:=nil;
      publicVars[i].varClass:=nil;
      if publicVarHash[h]=i then // removal from the list head
       publicVarHash[h]:=publicVars[i].next
      else begin // removal from the middle of the list
       m:=publicVarHash[h];
       while publicVars[m].next<>i do m:=publicVars[m].next;
       publicVars[m].next:=publicVars[i].next;
      end;
      publicVars[i].next:=lastFreeitem;
      lastFreeItem:=i;
      break;
     end;
   finally
    crSection.Leave;
   end;
  end;

 function FindConst(name:String8):integer;
  var
   a,b,c:integer;
  begin
   result:=-1;
   if length(publicConsts)=0 then exit;
   name:=name.ToLower;
   a:=0; b:=length(publicConsts)-1;
   while a<b do begin
    c:=(a+b) div 2;
    if name>publicConsts[c].lowname then a:=c+1 else b:=c;
   end;
   if name=publicConsts[b].lowname then result:=b;
  end;

 function FindConstValue(name:String8):String8;
  var
   i:integer;
  begin
   crSection.Enter;
   try
    i:=FindConst(name);
    if i>=0 then result:=publicConsts[i].value
     else result:='';
   finally
    crSection.Leave;
   end;
  end;

 procedure PublishConst(name:String8;value:String8);
  var
   j,n:integer;
   lowname:String8;
  begin
   ASSERT(ValidIdentifier(name),name+' is not a valid name');
   crSection.Enter;
   try
    j:=FindConst(name);
    if j>=0 then
     publicConsts[j].value:=value
    else begin
     lowname:=name.ToLower;
     n:=length(publicConsts);
     SetLength(publicConsts,n+1);
     while (n>0) and (publicConsts[n-1].lowname>lowname) do begin
      publicConsts[n]:=publicConsts[n-1];
      dec(n);
     end;
     publicConsts[n].name:=name;
     publicConsts[n].lowname:=lowname;
     publicConsts[n].value:=value;
    end;
   finally
    crSection.Leave;
   end;
  end;

 procedure UnpublishConst(name:String8);
  var
   i,n:integer;
  begin
   crSection.Enter;
   try
    n:=length(publicConsts)-1;
    i:=FindConst(name);
    if i<0 then exit;
    while (i<n) do begin
     publicConsts[i]:=publicConsts[i+1]; inc(i);
    end;
    SetLength(publicConsts,n);
   finally
    crSection.Leave;
   end;
  end;

 // Search only among global variables (the name must be lowercase!)
 function FindGlobal(name:String8;out varClass:TVarClass):pointer;
  var
   i:integer;
  begin
   result:=nil;
   varClass:=nil;
   if name='' then exit;
   crSection.Enter;
   try
    // the hash chains hold only live publications (a freed slot keeps its old name)
    i:=publicVarHash[NameHash(name)];
    while i>=0 do begin
     if publicVars[i].lowname=name then begin
      result:=publicVars[i].addr;
      varClass:=publicVars[i].varClass;
      break;
     end;
     i:=publicVars[i].next;
    end;
   finally
    crSection.Leave;
   end;
  end;

 // Recursive search of a field of the given object (the name must be lowercase!)
 function FindField(name:String8;out varClass:TVarClass;context:pointer=nil;contextClass:TVarClassStruct=nil):pointer;
  var
   p:integer;
   fieldname:String8;
   obj:pointer;
   objClass:TVarClass;
  begin
   p:=pos('.',name);
   result:=nil;
   varClass:=nil;
   if p>0 then begin
    fieldname:=copy(name,p+1,length(name)-p);
    SetLength(name,p-1);
    obj:=contextClass.GetField(context,name,objClass);
    if (obj<>nil) and objClass.InheritsFrom(TVarTypeStruct) then
     result:=FindField(fieldname,varClass,obj,TVarClassStruct(objClass));
   end else begin
    result:=contextClass.GetField(context,name,varClass)
   end;
  end;

 function FindListElement(index:String8;out varClass:TVarClass;context:pointer=nil;contextClass:TVarClassStruct=nil):pointer;
  begin
   result:=nil;
   varClass:=nil;
   raise EError.Create('FindListElement is not implemented');
  end;


 // Universal search
 function FindVar(name:String8;out varClass:TVarClass;context:pointer=nil;contextClass:TVarClassStruct=nil):pointer;
  var
   p:integer;
   field:String8;
   objClass:TVarClass;
   obj:pointer;
  begin
   result:=nil;
   name:=name.ToLower;
   if context<>nil then begin
    // try to get a field of the current object
    result:=FindField(name,varClass,context,contextClass);
    if result<>nil then exit;
   end;
   if name.EndsWith(']') then begin // element of array?
    p:=pos('[',name);
    if p>0 then begin
     field:=copy(name,p+1,length(name)-p-1);
     SetLength(name,p-1);
     obj:=FindGlobal(name,objClass);
     if (obj<>nil) and (objClass.InheritsFrom(TVarTypeList)) then
      result:=FindField(field,varClass,context,contextClass);
    end;
   end;
   p:=pos('.',name);
   if p>0 then begin // try to get a field of the specified object
    field:=copy(name,p+1,length(name)-p);
    SetLength(name,p-1);
    obj:=FindGlobal(name,objClass);
    if (obj<>nil) and objClass.InheritsFrom(TVarTypeStruct) then
     result:=FindField(field,varClass,obj,TVarClassStruct(objClass));
   end else // search among global variables
    result:=FindGlobal(name,varClass);
  end;

{ TVarTypeInteger }

class function TVarTypeInteger.GetValue(variable:pointer):String8;
 begin
  result:=Conv.ToStr(PInteger(variable)^);
 end;

class procedure TVarTypeInteger.SetValue(variable:pointer;v:String8);
 begin
  PInteger(variable)^:=Conv.ToInt(v);
 end;

{ TVarTypeCardinal }

class function TVarTypeCardinal.GetValue(variable:pointer):String8;
 begin
  result:='$'+IntToHex(PCardinal(variable)^,8);
 end;

class procedure TVarTypeCardinal.SetValue(variable:pointer;v:String8);
 begin
  PCardinal(variable)^:=StrToInt64(string(v));
 end;

{ TVarTypeBool }

class function TVarTypeBool.GetValue(variable:pointer):String8;
begin
 if PBoolean(variable)^ then result:='true'
  else result:='false';
end;

class procedure TVarTypeBool.SetValue(variable:pointer;v:String8);
begin
 v:=v.ToLower;
 if (v='on') or (v='true') or (v='1') or (v='yes') then PBoolean(variable)^:=true else
 if (v='off') or (v='false') or (v='0') or (v='no') then PBoolean(variable)^:=false else
 raise EWarning.Create(v+' is not a bool value');
end;


{ TVarTypeString }

class function TVarTypeString.GetValue(variable:pointer):String8;
 begin
  result:='"'+String8(PString(variable)^)+'"';
 end;

class procedure TVarTypeString.SetValue(variable:pointer;v:String8);
 begin
  PString(variable)^:=string(v);
 end;

{ TVarTypeString8 }
class function TVarTypeString8.GetValue(variable:pointer):String8;
begin
  result:=PString8(variable)^;
end;

class procedure TVarTypeString8.SetValue(variable:pointer;v:String8);
begin
  PString8(variable)^:=v;
end;


{ TVarTypeWideString }

class function TVarTypeWideString.GetValue(variable:pointer):String8;
 begin
  result:=UTF8.Encode(PWideString(variable)^);
 end;

class procedure TVarTypeWideString.SetValue(variable:pointer;v:String8);
 begin
  PWideString(variable)^:=UTF8.ToWide(v);
 end;

{ TVarTypeString32 }

class function TVarTypeString32.GetValue(variable:pointer):String8;
 begin
  result:=UTF8.Encode(PString32(variable)^);
 end;

class procedure TVarTypeString32.SetValue(variable:pointer;v:String8);
 begin
  PString32(variable)^:=UTF8.Decode(v);
 end;

{ TVarTypeNativeInt }

class function TVarTypeNativeInt.GetValue(variable:pointer):String8;
 begin
  result:=Conv.ToStr(int64(NativeInt(variable^)));
 end;

class procedure TVarTypeNativeInt.SetValue(variable:pointer;v:String8);
 begin
  NativeInt(variable^):=Conv.ToInt(v);
 end;


{ TVarType }

class function TVarTypeStruct.GetField(variable:pointer;fieldName:String8;
  out varClass:TVarClass):pointer;
 begin
  result:=nil;
  varClass:=nil;
 end;

class function TVarTypeStruct.GetValue(variable:pointer):String8;
 var
  sa:Strings8;
  i:integer;
  f:pointer;
  vc:TVarClass;
 begin
  sa:=ListFieldsOf(variable).Split(',');
  for i:=0 to length(sa)-1 do begin
   f:=GetField(variable,sa[i],vc);
   if f<>nil then
    sa[i]:=sa[i]+':'+vc.GetValue(f)
   else
    sa[i]:='<unknown>';
  end;
  result:='('+String8.Join(sa,', ')+')';
 end;

class function TVarType.GetValue(variable:pointer):String8;
 begin
  result:='<unknown>';
 end;


class function TVarTypeStruct.ListFields:String8;
 begin
  result:='';
 end;

class function TVarTypeStruct.ListFieldsOf(variable:pointer):String8;
 begin
  result:=ListFields;
 end;

{ TVarTypeArray }
class function TVarTypeList.GetField(variable:pointer;index:String8;
  out varClass:TVarClass):pointer;
 begin
  result:=nil;
  varClass:=nil;
 end;

class function TVarTypeList.GetValue(variable:pointer):String8;
 begin
  result:='['+listIndices+']';
 end;

class function TVarTypeList.ListIndices:String8;
 begin
  result:='';
 end;


var
 i:integer;

{ TVarTypeRect }

class function TVarTypeRect.GetField(variable:pointer;fieldName:String8;
  out varClass:TVarClass):pointer;
begin
 varClass:=TVarTypeInteger;
 if fieldname='left' then result:=@(PRect(variable)^.left) else
 if fieldname='top' then result:=@(PRect(variable)^.top) else
 if fieldname='right' then result:=@(PRect(variable)^.right) else
 if fieldname='bottom' then result:=@(PRect(variable)^.bottom) else
 result:=nil;
end;

class function TVarTypeRect.ListFields:String8;
begin
 result:='left,top,right,bottom';
end;

{ TVarTypeRect2s }

class function TVarTypeRect2s.GetField(variable:pointer;fieldName:String8;
  out varClass:TVarClass):pointer;
begin
 varClass:=TVarTypeSingle;
 with PRect2(variable)^ do
  if fieldname='x1' then result:=@(x1) else
  if fieldname='y1' then result:=@(y1) else
  if fieldname='x2' then result:=@(x2) else
  if fieldname='y2' then result:=@(y2) else
  result:=nil;
end;

class function TVarTypeRect2s.GetValue(variable:pointer):String8;
begin
 with PRect2(variable)^ do
  result:=Format('(%f,%f,%f,%f)',[x1,y1,x2,y2]);
end;

class function TVarTypeRect2s.ListFields:String8;
begin
 result:='x1,y1,x2,y2';
end;

class procedure TVarTypeRect2s.SetValue(variable:pointer;v:String8);
var
 r:PRect2;
 sa:Strings8;
begin
 r:=variable;
 if v.Same('TopLeft') then r^.Init(0,0,0,0) else
 if v.Same('TopRight') then r^.Init(1,0,1,0) else
 if v.Same('BottomLeft') then r^.Init(0,1,0,1) else
 if v.Same('BottomRight') then r^.Init(1,1,1,1) else
 if v.Same('Center') then r^.Init(0.5,0.5,0.5,0.5) else
 with r^ do begin
  sa:=v.Split(',');
  if length(sa)>0 then x1:=Conv.ToFloat(sa[0]);
  if length(sa)>1 then y1:=Conv.ToFloat(sa[1]);
  if length(sa)>2 then x2:=Conv.ToFloat(sa[2]);
  if length(sa)>3 then y2:=Conv.ToFloat(sa[3]);
 end;
end;

{ TVarTypeEnum }

class function TVarTypeEnum.ListValues:String8;
begin
 result:='';
end;

{ TVarTypeSingle }

class function TVarTypeSingle.GetValue(variable:pointer):String8;
begin
 result:=FloatToStrF(PSingle(variable)^,ffGeneral,6,0); // 6 digits: the last bit of a single is noise
end;

class procedure TVarTypeSingle.SetValue(variable:pointer;v:String8);
begin
 PSingle(variable)^:=Conv.ToFloat(v);
end;

// Tag=1 - max, tag=2 - min
function fMinMax(params:String8;tag:integer;context:pointer;contextClass:TVarClassStruct):double;
var
 sa:Strings8;
 i:integer;
 v:double;
begin
 case tag of
  1:result:=-MaxDouble;
  2:result:=MaxDouble;
 end;
 sa:=params.Split(',');   // problem with min(3,max(2,1),3) - comma inside parentheses!
 for i:=0 to length(sa)-1 do begin
  v:=EvalFloat(sa[i],nil,context,contextClass);
  case tag of
   1:if v>result then result:=v;
   2:if v<result then result:=v;
  end;
 end;
end;

function fChoose(params:String8;tag:integer;context:pointer;contextClass:TVarClassStruct):double;
var
 sa:Strings8;
 v:double;
begin
 sa:=params.Split(','); // problem with commas in nested functions
 if length(sa)<3 then raise EWarning.Create('Invalid parameters: '+params);
 v:=EvalFloat(sa[0],nil,context,contextClass);
 if abs(v)>0.00000001 then result:=EvalFloat(sa[1],nil,context,contextClass)
  else result:=EvalFloat(sa[2],nil,context,contextClass);
end;

function fFunc(params:String8;tag:integer;context:pointer;contextClass:TVarClassStruct):double;
 begin
  result:=EvalFloat(params,nil,context,contextClass);
  case tag of
   1:result:=round(result);
   2:result:=trunc(result);
   3:result:=frac(result);
   4:result:=sqr(result);
   5:result:=sqrt(result);
   6:result:=ln(result);
   11:result:=sin(result);
   12:result:=cos(result);
   13:result:=tan(result);
  end;
 end;

{ Tuning descriptions }

type
 PVarInfo=^TVarInfo;

function TVarInfo.HasRange:boolean;
begin
 result:=minValue<maxValue;
end;

// Index of a description by lowercase name; not found - -1-(insert position). Under crSection
function FindInfo(const lowname:String8):integer;
var
 a,b,c:integer;
begin
 a:=0; b:=high(varInfoKeys);
 while a<=b do begin
  c:=(a+b) div 2;
  if varInfoKeys[c]=lowname then exit(c);
  if varInfoKeys[c]<lowname then a:=c+1 else b:=c-1;
 end;
 result:=-1-a;
end;

// Description of a name for editing, added if missing. Under crSection; the pointer
// is valid until the lock is left
function EditInfo(const name:String8):PVarInfo;
var
 lowname:String8;
 i,n,pos:integer;
begin
 lowname:=name.ToLower;
 pos:=FindInfo(lowname);
 if pos<0 then begin
  pos:=-1-pos;
  n:=length(varInfos);
  SetLength(varInfos,n+1);
  SetLength(varInfoKeys,n+1);
  for i:=n downto pos+1 do begin
   varInfos[i]:=varInfos[i-1];
   varInfoKeys[i]:=varInfoKeys[i-1];
  end;
  varInfos[pos]:=Default(TVarInfo);
  varInfos[pos].name:=name;
  varInfoKeys[pos]:=lowname;
 end;
 result:=@varInfos[pos];
end;

procedure SetRange(info:PVarInfo;minValue,maxValue,step:single;scale:TVarScale);
begin
 info^.minValue:=minValue;
 info^.maxValue:=maxValue;
 info^.step:=step;
 info^.scale:=scale;
end;

procedure SetFlag(info:PVarInfo;flag:TVarInfoFlag;value:boolean);
begin
 if value then include(info^.flags,flag)
  else exclude(info^.flags,flag);
end;

function TVarRef.Group(const path:String8):TVarRef;
begin
 crSection.Enter;
 try EditInfo(name)^.group:=path; finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.Caption(const st:String8):TVarRef;
begin
 crSection.Enter;
 try EditInfo(name)^.caption:=st; finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.Hint(const st:String8):TVarRef;
begin
 crSection.Enter;
 try EditInfo(name)^.hint:=st; finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.Units(const st:String8):TVarRef;
begin
 crSection.Enter;
 try EditInfo(name)^.units:=st; finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.Limits(low,high:double):TVarRef;
var
 info:PVarInfo;
begin
 if not (low<high) then raise EWarning.Create('Invalid limits for '+name);
 crSection.Enter;
 try
  info:=EditInfo(name);
  info.lowerLimit:=low;
  info.upperLimit:=high;
 finally
  crSection.Leave;
 end;
 result:=self;
end;

function TVarRef.Range(minValue,maxValue:single;step:single):TVarRef;
begin
 ASSERT(minValue<maxValue,'Range of '+name);
 ASSERT(step>=0,'Range step of '+name);
 crSection.Enter;
 try SetRange(EditInfo(name),minValue,maxValue,step,TVarScale.Linear); finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.LogRange(minValue,maxValue:single):TVarRef;
begin
 ASSERT((minValue>0) and (minValue<maxValue),'LogRange of '+name);
 crSection.Enter;
 try SetRange(EditInfo(name),minValue,maxValue,0,TVarScale.Log); finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.CubicRange(minValue,maxValue:single):TVarRef;
begin
 ASSERT(minValue<maxValue,'CubicRange of '+name);
 crSection.Enter;
 try SetRange(EditInfo(name),minValue,maxValue,0,TVarScale.Cubic); finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.ReadOnly(value:boolean):TVarRef;
begin
 crSection.Enter;
 try SetFlag(EditInfo(name),TVarInfoFlag.ReadOnly,value); finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.ApplyOnRelease(value:boolean):TVarRef;
begin
 crSection.Enter;
 try SetFlag(EditInfo(name),TVarInfoFlag.ApplyOnRelease,value); finally crSection.Leave; end;
 result:=self;
end;

function TVarRef.Changed(flag:PBoolean):TVarRef;
begin
 crSection.Enter;
 try EditInfo(name)^.changed:=flag; finally crSection.Leave; end;
 result:=self;
end;

function DescribeVar(const name:String8):TVarRef;
begin
 ASSERT(ValidIdentifier(name),name+' is not a valid identifier');
 result.name:=name;
 crSection.Enter;
 try EditInfo(name); finally crSection.Leave; end; // listed even before any setter
end;

function GetVarInfo(const name:String8;out info:TVarInfo):boolean;
var
 i:integer;
begin
 crSection.Enter;
 try
  i:=FindInfo(name.ToLower);
  result:=i>=0;
  if result then info:=varInfos[i]
   else info:=Default(TVarInfo);
 finally
  crSection.Leave;
 end;
end;

function ListDescribedVars:Strings8;
var
 i:integer;
begin
 result:=nil;
 crSection.Enter;
 try
  SetLength(result,length(varInfos));
  for i:=0 to high(varInfos) do result[i]:=varInfos[i].name;
 finally
  crSection.Leave;
 end;
end;

procedure SetPublicValue(const name,value:String8);
var
 p:pointer;
 vc:TVarClass;
begin
 p:=FindVar(name,vc);
 if (p=nil) or (vc=nil) then raise EWarning.Create(name+' is not defined');
 SetPublicValue(p,vc,value);
end;

procedure SetPublicValue(variable:pointer;varClass:TVarClass;const value:String8);
var
 i,j:integer;
 flag:PBoolean;
 number:double;
begin
 ASSERT((variable<>nil) and (varClass<>nil));
 // Pointer writes can target aliases. Check all applicable limits before
 // calling a setter so a rejected edit cannot change the value or dirty flag.
 crSection.Enter;
 try
  for i:=0 to high(publicVars) do begin
   if publicVars[i].addr<>variable then continue;
   j:=FindInfo(publicVars[i].lowname);
   if j<0 then continue;
   with varInfos[j] do begin
    if lowerLimit>=upperLimit then continue;
    if varClass.InheritsFrom(TVarTypeSingle) then number:=Conv.ToFloat(value)
    else if varClass.InheritsFrom(TVarTypeInteger) then number:=Conv.ToInt(value)
    else if varClass.InheritsFrom(TVarTypeCardinal) then number:=StrToInt64(string(value))
    else raise EWarning.Create('Numeric limits require a number');
    if not ((number>=lowerLimit) and (number<=upperLimit)) then
     raise EWarning.Create('Expected '+FloatToStr(lowerLimit)+' .. '+FloatToStr(upperLimit));
   end;
  end;
 finally
  crSection.Leave;
 end;
 varClass.SetValue(variable,value); // raises on a bad value: the flag stays as is
 // changed flags of the described publications at this address
 crSection.Enter;
 try
  for i:=0 to high(publicVars) do begin
   if publicVars[i].addr<>variable then continue;
   j:=FindInfo(publicVars[i].lowname);
   if j<0 then continue;
   flag:=varInfos[j].changed;
   if flag=nil then continue;
   MemoryBarrier; // the owner reads the flag in another thread: the value must be visible first
   flag^:=true;
  end;
 finally
  crSection.Leave;
 end;
end;

initialization
 try
  crSection.Init('Publics',300);
  for i:=0 to high(publicVarHash) do
    publicVarHash[i]:=-1;
  lastFreeItem:=-1;
  PublishFunction('max',fMinMax,1);
  PublishFunction('min',fMinMax,2);
  PublishFunction('if',fChoose,1);
  PublishFunction('round',fFunc,1);
  PublishFunction('trunc',fFunc,2);
  PublishFunction('frac',fFunc,3);
  PublishFunction('sqr',fFunc,4);
  PublishFunction('sqrt',fFunc,5);
  PublishFunction('ln',fFunc,6);
  PublishFunction('sin',fFunc,11);
  PublishFunction('cos',fFunc,12);
  PublishFunction('tan',fFunc,13);
  {$IFDEF FPC}DefaultFormatSettings.{$ELSE}FormatSettings.{$ENDIF}DecimalSeparator:='.';
 except
  on e:Exception do Log.Error('Publics: '+ExceptionMsg(e));
 end;
finalization
  crSection.Cleanup;
end.
