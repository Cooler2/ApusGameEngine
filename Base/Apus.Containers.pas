// Algorithmic containers: trees, heaps, queues and object lists
//
// SCOPE: In-memory generic/container primitives for fast insert/search/pop operations.
// Used by modules that need lightweight data structures without domain logic.
//
// ADD HERE: New container types (queues, heaps, trees, sets), container helpers.
// DON'T ADD: Hash maps (use Apus.HashMaps), binary streams (use Apus.Types),
// record sorting helpers (use Apus.Types), domain-specific caches/storage.

// Copyright (C) 2002-2026 Ivan Polyacov, ivan@apus-software.com
// This file is licensed under the terms of BSD-3 license (see license.txt)
// This file is a part of the Apus Base Library (https://github.com/Cooler2/ApusGameEngine)

{$M-,H+,R-,Q-}
{$I defines.inc}
unit Apus.Containers;

interface
uses Apus.Core, Classes;

type
 TErrorState=(
  esNoError       =  0,
  esEmpty         =  1,
  esNotFound      =  2,
  esNoMoreItems   =  3,
  esOverflow      =  4);



 // --------------------------------------
 // Structures of comparable items
 // --------------------------------------
 // Base class for custom structures items
 TBaseItem=class
  value:integer;
  function Compare(item:TBaseItem):integer; virtual;
 end;
 // Container with integer key
 TIntItem=class(TBaseItem)
  data:pointer;
  constructor Create(key:integer;content:pointer);
 end;
 // Container with floating-point key
 TFloatItem=class(TBaseItem)
  value:double;
  data:pointer;
  constructor Create(key:double;content:pointer);
  function Compare(item:TBaseItem):integer; override;
 end;
 // Container with string key
 PString=^string;
 TStrItem=class(TBaseItem)
  value:PString;
  data:pointer;
  constructor Create(var key:string;content:pointer);
  function Compare(item:TBaseItem):integer; override;
 end;

 THeap=class
  items:array of TBaseItem;
  hSize,count:integer;  // can be readed: size of heap and count of elements
  lastError:TErrorState;    // status of the last operation
  constructor Create(HeapSize:integer); // Create a new heap with given capacity
  procedure Put(item:TBaseItem); // Full: esOverflow, caller retains the rejected item
  function Get:TBaseItem; // Get item from the top of the heap
  destructor Destroy; override; // Destroy the heap (but not its elements if any!)
  procedure ClearAndDestroy; virtual; // Destroy heap and all its elements
 end;

 // Data item for FIFO or priorited queues
 TDataItem=record
  data:integer;
  value:single; // used as priority for priorited queue
  ptr:pointer;
 end;
 TDataItems=array of TDataItem;

 // Generic data queue
 TQueue=object
  procedure Init(size:integer);
  procedure Clear;
  function Add(const item:TDataItem):boolean;
  function Get(out item:TDataItem):boolean;
  function Empty:boolean;
  function Count:integer;
 private
  data:array of TDataItem;
  lock:integer;
  used:integer; // first used element (if not equal to last)
  free:integer; // first free element
 end;

 // Generic queue
 TGenQueue<T>=record
  procedure Init(size:integer);
  procedure Clear;
  function Add(const item:T):boolean;
  function Get(out item:T):boolean; overload;
  function Get:T; overload; // This is not very thread-safe
  function Empty:boolean;
  function Count:integer;
 private
  data:array of T;
  lock:integer;
  used:integer; // first used element (if not equal to last)
  free:integer; // first free element
  class procedure ClearManaged(var items:array of T;var guard,head,tail:integer); static;
 end;

 // Growable array for often appended data (logs, samples, history): Count is separate
 // from Capacity, growth is amortized (x2), Clear keeps the memory for the next fill.
 // items[0..Count-1] are valid and contiguous (direct access, no checks); the rest is reserve.
 // Managed elements (strings, interfaces) are released by Clear/Pop/SetCount.
 // No Init needed: a fresh variable is empty. Don't copy it by assignment (storage is shared)
 TGrowArray<T>=record
  items:array of T; // storage: length(items) = Capacity
  function Add(const item:T):integer; // returns the index of the new item
  procedure Reserve(minCapacity:integer); // Capacity>=minCapacity, never shrinks
  procedure Clear(freeMemory:boolean=false); // Count:=0; storage is kept unless freeMemory
  procedure SetCount(newCount:integer); // new items are Default(T), dropped ones are released
  function Get(index:integer):T; inline; // index is checked by ASSERT
  function Last:T;
  function Pop:T; // return the last item and remove it
  function ItemPtr(index:integer):pointer; inline; // items index..Count-1 follow it in memory
  function Count:integer; inline;
  function Capacity:integer; inline;
  function IsEmpty:boolean; inline;
 private
  fCount:integer; // valid only while items<>nil: locals are not zeroed, managed items are
  procedure Grow(minCapacity:integer);
  procedure Release(from,upto:integer); // reset items[from..upto-1] to Default(T)
 end;

 TPriorityFunc=function(const item:TDataItem):single;

 // Priotity queue
 TPriorityQueue=object
  count:integer;
  procedure Init(size:integer);
  function Add(const item:TDataItem):boolean; // returns true if added, false - queue is full
  function Get(out item:TDataItem):boolean;
  function WaitFor(out item:TDataItem;timeMS:integer=100):boolean;
  function IsEmpty:boolean; // just for name
  procedure UpdatePriorities(priorityFunc:TPriorityFunc);
 private
  lock:integer;
  data:TDataItems;
 end;

 // Simple list of objects
 TObjectList=object
  count:integer;
  procedure Clear(freeObjects:boolean=false);
  function Add(obj:TObject;uniqueOnly:boolean=false):boolean; overload;
  function Add(list:TObjectList):boolean; overload;
  function Remove(obj:TObject;keepOrder:boolean=false):boolean; overload; // removes only the 1-st found reference, returns false if not found
  function Remove:TObject; overload; // get the last object
  function RemoveFirst:TObject; overload; // get the first object
  procedure FreeAll; // Free all objects and clear the list
  function Get(index:cardinal):TObject;
  function GetAll:TObjectArray;
 private
  initialized:string;
  lock:integer;
  data:TObjectArray;
  procedure Init;
 end;

 // Simple list of variants
{ TSimpleList=record
  values:array of variant;
  procedure Add(v:variant);
 end;}

 // --------------------------------------
 // Structures of arbitrary items
 // --------------------------------------

 // Traversing modes
 TraverseMode=(ChildrenFirst, // Handle children, then root (depth-search)
               RootFirst,     // Handle root, then children (depth-search)
               byLevels);     // width-search (by levels)
 // Iterator for tree traverse
 // depth - item's depth (distance from root, for depth-search only)
 // item - TGenericTree object
 TTreeIterator=procedure(depth:integer;item:TObject);

 // Generic tree
 TGenericTree=class
  private
   parent:TGenericTree;
   selfIndex:integer; // index in parent's children list
   children:TList;
  public
   data:pointer;
   freeObjects:boolean; // treat data as objects and free them
   preserveOrder:boolean; // true if order of children must be preserved
   constructor Create(useObjects:boolean=false;useOrder:boolean=false);
   destructor Destroy; override;
   function GetParent:TGenericTree;
   function GetIndex:integer; // return index in parent's children list
   function GetChildrenCount:integer;
   function GetChild(index:integer):TGenericTree;
   // Add child to the end of the children list, return it's index
   function AddChild(item:pointer):integer;
   // Insert child item to specified position
   procedure InsertChild(item:pointer;index:integer);
   // Traverse this tree
   procedure Traverse(mode:TraverseMode;iterator:TTreeiterator);
 end;

 // INCOMPLETED CODE
 TTreeItem=class
  weight:integer;
  key:integer;
  data:pointer;
  left,right,parent:TTreeItem;
  function Compare(item:TTreeItem):integer;
 end;
 TTree=class
  root:TTreeItem;
  constructor Create;
  destructor Destroy; override;
 end;
 // END OF INCOMPLETED CODE


implementation
 uses SysUtils, Variants
   {$IFDEF DELPHI},windows{$ENDIF}; // FPC has built-in support (RTL) for atomic operations

 const
  _INITIALIZED_:string='INITIALIZED'; // marker string used to check whether a structure was initialized


 function TBaseItem.Compare;
  begin
   if value>item.value then result:=1 else
    if value<item.value then result:=-1 else
     result:=0;
  end;

 constructor TIntItem.Create;
  begin
   value:=key;
   data:=content;
  end;

 constructor TFloatItem.Create;
  begin
   value:=key;
   data:=content;
  end;

 function TFloatItem.Compare;
  begin
   if not (item is TFloatItem) then exit(0);
   if value>(item as TFloatItem).value then result:=1 else
    if value<(item as TFloatItem).value then result:=-1 else
     result:=0;
  end;

 function TTreeItem.Compare;
  begin
    if key>item.key then result:=1 else
    if key<item.key then result:=-1 else
     result:=0;
  end;


 constructor TStrItem.Create;
  begin
   value:=addr(key);
   data:=content;
  end;

 function TStrItem.Compare;
  begin
   if not (item is TStrItem) then exit(0);
   if value^>(item as TStrItem).value^ then result:=1 else
    if value^<(item as TStrItem).value^ then result:=-1 else
     result:=0;
  end;

 constructor THeap.Create;
  begin
   hSize:=HeapSize+1;
   SetLength(items,hSize);
   count:=0; LastError:=esNoError;
  end;

 procedure THeap.Put;
  var
   p:integer;
  begin
   if count>=high(items) then begin
    LastError:=esOverflow;
    exit;
   end;
   inc(count);
   p:=count;
   while (p>1) and (item.compare(items[p div 2])<0) do begin
    items[p]:=items[p div 2];
    p:=p div 2;
   end;
   items[p]:=item;
   LastError:=esNoError;
  end;

 function THeap.Get;
  var
   p,p1,p2:integer;
  begin
   if count=0 then begin
    result:=nil;
    LastError:=esEmpty;
    exit;
   end;
   result:=items[1];
   dec(count);
   p:=1;
   repeat
    p1:=p*2;
    if p1>count then break;
    p2:=p1+1;
    if (p2<=count) and (items[p2].compare(items[p1])<0) then
      p1:=p2;
    if items[p1].compare(items[count+1])<0 then begin
     items[p]:=items[p1];
     p:=p1;
    end else break;
   until false;
   items[p]:=items[count+1];
   LastError:=esNoError;
  end;

 destructor THeap.Destroy;
  begin
   SetLength(items,0);
   count:=0;
  end;

 procedure THeap.ClearAndDestroy;
  var
   i:integer;
  begin
   for i:=1 to count do
    items[i].destroy;
   count:=0;
   SetLength(items,0);
   Free;
  end;

 constructor TTree.Create;
  begin
   root:=nil;
  end;

 destructor TTree.Destroy;
  begin
  end;

{ TGenericTree }

function TGenericTree.AddChild(item: pointer): integer;
 var
  t:TGenericTree;
begin
  t:=TGenerictree.Create(FreeObjects,PreserveOrder);
  t.data:=item;
  t.parent:=self;
  t.SelfIndex:=children.Count;
  result:=children.Add(t);
end;

constructor TGenericTree.Create;
begin
  parent:=nil;
  data:=nil;
  children:=TList.Create;
  FreeObjects:=UseObjects;
  PreserveOrder:=useOrder;
end;

destructor TGenericTree.Destroy;
 var
  o:TObject;
  item:TGenericTree;
  i:integer;
begin
  // Destroy children
  while children.count>0 do begin
   item:=children[children.count-1];
   item.destroy;
  end;
  children.destroy;
  // Free object
  if FreeObjects then begin
   o:=data;
   o.Free;
  end;
  // Remove from parent's children
  if parent<>nil then begin
   if PreserveOrder then begin
    parent.children.Delete(SelfIndex);
    // Fix SelfIndex for the shifted elements
    for i:=SelfIndex to parent.children.Count-1 do begin
     item:=parent.children[i];
     item.SelfIndex:=i;
    end;
   end else begin
    // Remove by swapping with the last element, then shrinking the list
    if SelfIndex<parent.children.Count-1 then begin
     parent.children[SelfIndex]:=parent.children[parent.children.Count-1];
     item:=parent.children[SelfIndex];
     item.SelfIndex:=SelfIndex;
    end;
    parent.children.Delete(parent.children.Count-1);
   end;
  end;
  inherited;
end;

function TGenericTree.GetChild(index: integer): TGenericTree;
begin
 result:=children[index];
end;

function TGenericTree.GetChildrenCount: integer;
begin
 result:=children.count;
end;

function TGenericTree.GetIndex: integer;
begin
 result:=SelfIndex;
end;

function TGenericTree.GetParent: TGenericTree;
begin
 result:=parent;
end;

procedure TGenericTree.InsertChild(item: pointer; index: integer);
 var
  t,t2:TGenericTree;
  i:integer;
begin
  if index<0 then
   raise EError.Create('GenericTree: invalid index');
  if index>=children.count then begin
    AddChild(item);
    exit;
  end;
  t:=TGenerictree.Create(FreeObjects,PreserveOrder);
  t.data:=item;
  t.parent:=self;
  t.SelfIndex:=index;
  if PreserveOrder then begin
   children.Insert(index,t);
   for i:=index to children.count-1 do begin
    t:=children[i];
    t.selfIndex:=i;
   end;
  end else begin
   children.Add(nil);
   t2:=children[index];
   children[children.count-1]:=t2;
   t2.SelfIndex:=children.count-1;
   children[index]:=t;
  end;
end;

procedure TGenericTree.Traverse(mode:TraverseMode;iterator:TTreeIterator);
  // Depth-search: children, then root
  procedure DepthSearch(node:TGenericTree;depth:integer;rootFirst:boolean);
  var
    i:integer;
  begin
    if rootFirst then
      iterator(depth,node);
    for i:=0 to node.children.count-1 do
      DepthSearch(node.children[i],depth+1,rootFirst);
    if not rootFirst then
      iterator(depth,node);
  end;
  // Width-search
  procedure WidthSearch;
  var
    queue:TList;
    index,i:integer;
    item:TGenericTree;
  begin
    queue:=TList.Create;
    try
      queue.Add(self);
      index:=0;
      while index<queue.Count do begin
        item:=queue[index];
        inc(index);
        iterator(0,item);
        for i:=0 to item.children.Count-1 do
          queue.Add(item.children[i]);
      end;
    finally
      queue.Free;
    end;
  end;
begin
  case mode of
    ChildrenFirst:DepthSearch(self,0,false);
    RootFirst:DepthSearch(self,0,true);
    ByLevels:WidthSearch;
  end;
end;

{ TQueue }

function TQueue.Add(const item:TDataItem):boolean;
 var
  f:integer;
 begin
  result:=false;
  ASSERT(length(data)>0);
  SpinLock(lock);
  try
   f:=free;
   inc(f);
   if f>high(data) then f:=0;
   if f=used then exit;
   data[free]:=item;
   free:=f;
   result:=true;
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TQueue.Clear;
 begin
  SpinLock(lock);
  used:=0; free:=0;
  SpinUnlock(lock);
 end;

function TQueue.Count:integer;
 begin
  SpinLock(lock);
  result:=free-used;
  if result<0 then inc(result,length(data));
  SpinUnlock(lock);
 end;

function TQueue.Empty:boolean;
 begin
  SpinLock(lock);
  result:=used=free;
  SpinUnlock(lock);
 end;

function TQueue.Get(out item:TDataItem):boolean;
 begin
  ASSERT(length(data)>0);
  if length(data)=0 then exit(false);
  SpinLock(lock);
  try
   if used<>free then begin
    result:=true;
    item:=data[used];
    inc(used);
    if used>high(data) then used:=0;
   end else
    result:=false;
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TQueue.Init(size:integer);
 begin
  ASSERT(data=nil);
  SetLength(data,size);
  used:=0; free:=0;
  lock:=0;
 end;

 { TGenQueue }

function TGenQueue<T>.Add(const item:T):boolean;
 var
  f:integer;
 begin
  result:=false;
  ASSERT(length(data)>0);
  SpinLock(lock);
  try
   f:=free;
   inc(f);
   if f>high(data) then f:=0;
   if f=used then exit;
   data[free]:=item;
   free:=f;
   result:=true;
  finally
   SpinUnlock(lock);
  end;
 end;

// Keep one reference to each removed value until after the lock is released.
// The static helper keeps managed locals and the address of Self out of the
// unmanaged Clear specialization. Temporary space scales with occupancy.
class procedure TGenQueue<T>.ClearManaged(var items:array of T;var guard,head,tail:integer);
 var
  removed:array of T;
  n,i:integer;
 begin
  SpinLock(guard);
  try
   n:=tail-head;
   if n<0 then inc(n,length(items));
   SetLength(removed,n);
   for i:=0 to n-1 do begin
    removed[i]:=items[head];
    items[head]:=Default(T);
    inc(head);
    if head>high(items) then head:=0;
   end;
   head:=0; tail:=0;
  finally
   SpinUnlock(guard);
  end;
 end;

procedure TGenQueue<T>.Clear;
 begin
  if IsManagedType(T) then ClearManaged(data,lock,used,free)
  else begin
   SpinLock(lock);
   used:=0; free:=0;
   SpinUnlock(lock);
  end;
 end;

function TGenQueue<T>.Count:integer;
 begin
  SpinLock(lock);
  result:=free-used;
  if result<0 then inc(result,length(data));
  SpinUnlock(lock);
 end;

function TGenQueue<T>.Empty:boolean;
 begin
  SpinLock(lock);
  result:=used=free;
  SpinUnlock(lock);
 end;

function TGenQueue<T>.Get:T;
 begin
  if not Get(result) then
   raise EWarning.Create('Queue is empty');
 end;

function TGenQueue<T>.Get(out item:T):boolean;
 begin
  result:=false;
  ASSERT(length(data)>0);
  if length(data)=0 then exit;
  SpinLock(lock);
  try
   if used<>free then begin
    result:=true;
    item:=data[used];
    if IsManagedType(T) then data[used]:=Default(T);
    inc(used);
    if used>high(data) then used:=0;
   end else
    result:=false;
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TGenQueue<T>.Init(size:integer);
 begin
  ASSERT(data=nil);
  SetLength(data,size);
  used:=0; free:=0;
  lock:=0;
 end;

{ TGrowArray<T> }

function TGrowArray<T>.Count:integer;
 begin
  if items=nil then result:=0
   else result:=fCount;
 end;

function TGrowArray<T>.Capacity:integer;
 begin
  result:=length(items);
 end;

function TGrowArray<T>.IsEmpty:boolean;
 begin
  result:=Count=0;
 end;

procedure TGrowArray<T>.Grow(minCapacity:integer);
 var
  newCap:integer;
 begin
  newCap:=length(items);
  if newCap<16 then newCap:=16;
  while newCap<minCapacity do
   if newCap>MaxInt div 2 then newCap:=minCapacity // doubling would overflow
    else newCap:=newCap*2;
  Reserve(newCap);
 end;

procedure TGrowArray<T>.Reserve(minCapacity:integer);
 begin
  ASSERT(minCapacity>=0);
  if items=nil then fCount:=0;
  if minCapacity>length(items) then SetLength(items,minCapacity);
 end;

function TGrowArray<T>.Add(const item:T):integer;
 begin
  if items=nil then Grow(1)
  else
  if fCount=length(items) then begin
   ASSERT(fCount<MaxInt);
   Grow(fCount+1);
  end;
  items[fCount]:=item;
  result:=fCount;
  inc(fCount);
 end;

procedure TGrowArray<T>.Release(from,upto:integer);
 var
  i:integer;
 begin
  for i:=from to upto-1 do
   items[i]:=Default(T);
 end;

procedure TGrowArray<T>.Clear(freeMemory:boolean);
 begin
  if freeMemory then begin
   items:=nil;
   fCount:=0;
   exit;
  end;
  if IsManagedType(T) then Release(0,Count);
  fCount:=0;
 end;

procedure TGrowArray<T>.SetCount(newCount:integer);
 var
  n:integer;
 begin
  ASSERT(newCount>=0);
  n:=Count;
  if newCount>n then begin
   if newCount>length(items) then Grow(newCount);
   Release(n,newCount); // reserve slots may hold stale unmanaged values
  end else
   if IsManagedType(T) then Release(newCount,n);
  if items<>nil then fCount:=newCount;
 end;

function TGrowArray<T>.Get(index:integer):T;
 begin
  ASSERT((index>=0) and (index<Count));
  result:=items[index];
 end;

function TGrowArray<T>.Last:T;
 begin
  ASSERT(Count>0);
  result:=items[fCount-1];
 end;

function TGrowArray<T>.Pop:T;
 begin
  ASSERT(Count>0);
  dec(fCount);
  result:=items[fCount];
  if IsManagedType(T) then items[fCount]:=Default(T);
 end;

function TGrowArray<T>.ItemPtr(index:integer):pointer;
 begin
  ASSERT((index>=0) and (index<Count));
  result:=@items[index];
 end;


{ TPriorityQueue }

function TPriorityQueue.Add(const item:TDataItem):boolean;
 var
  p:integer;
 begin
  SpinLock(lock);
  try
   if count>=high(data) then exit(false);
   result:=true;
   inc(count);
   p:=count;
   while (p>1) and (item.value>data[p div 2].value) do begin
    data[p]:=data[p div 2];
    p:=p div 2;
   end;
   data[p]:=item;
  finally
   SpinUnlock(lock);
  end;
 end;

function TPriorityQueue.IsEmpty:boolean;
 begin
  result:=count=0;
 end;

function TPriorityQueue.Get(out item:TDataItem):boolean;
 var
  p,p1,p2:integer;
 begin
  SpinLock(lock);
  try
   if count=0 then exit(false);
   item:=data[1];
   dec(count);
   p:=1;
   repeat
    p1:=p*2;
    if p1>count then break;
    p2:=p1+1;
    if (p2<=count) and (data[p2].value>data[p1].value) then
      p1:=p2;
    if data[p1].value>data[count+1].value then begin
     data[p]:=data[p1];
     p:=p1;
    end else break;
   until false;
   data[p]:=data[count+1];
   data[count+1].value:=0.0/0.0;
   result:=true;
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TPriorityQueue.UpdatePriorities(priorityFunc:TPriorityFunc);
 var
  tmp:TDataItems;
  i,p:integer;
 begin
  if count=0 then exit;
  SpinLock(lock);
  try
   tmp:=Copy(data,1,count);
   count:=0;
   for i:=0 to high(tmp) do begin
    tmp[i].value:=PriorityFunc(tmp[i]);
    inc(count);
    p:=count;
    while (p>1) and (tmp[i].value>data[p div 2].value) do begin
     data[p]:=data[p div 2];
     p:=p div 2;
    end;
    data[p]:=tmp[i];
   end;
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TPriorityQueue.Init(size:integer);
 begin
  lock:=0;
  count:=0;
  SetLength(data,size+1);
  data[0].value:=1.0e38;
 end;

function TPriorityQueue.WaitFor(out item:TDataItem;timeMS:integer):boolean;
 var
  deadline:int64;
 begin
  if Get(item) then exit(true);
  deadline:=CoreTime.Ticks+timeMS;
  repeat
   sleep(1);
   if Get(item) then exit(true);
  until CoreTime.Ticks>=deadline;
  result:=false;
 end;

{ TObjectList }

function TObjectList.Add(obj:TObject;uniqueOnly:boolean=false):boolean;
 var
  i:integer;
 begin
  result:=false;
  ASSERT(obj<>nil);
  if initialized='' then Init;
  SpinLock(lock);
  try
   if uniqueOnly then
    for i:=0 to count-1 do
     if data[i]=obj then exit;
   result:=true;
   if count>high(data) then
    SetLength(data,count+count div 2);
   data[count]:=obj;
   inc(count);
  finally
   SpinUnlock(lock);
  end;
 end;

function TObjectList.Remove:TObject;
 begin
  if initialized='' then Init;
  SpinLock(lock);
  try
   if count>0 then begin
    dec(count);
    result:=data[count];
    data[count]:=nil;
   end else
    result:=nil;
  finally
   SpinUnlock(lock);
  end;
 end;

function TObjectList.RemoveFirst:TObject;
 begin
  if initialized='' then Init;
  SpinLock(lock);
  try
   if count>0 then begin
    result:=data[0];
    dec(count);
    if count>0 then
     move(data[1],data[0],count*sizeof(pointer));
    data[count]:=nil;
   end else
    result:=nil;
  finally
   SpinUnlock(lock);
  end;
 end;

function TObjectList.Remove(obj:TObject;keepOrder:boolean=false):boolean;
 var
  i:integer;
 begin
  if initialized='' then Init;
  result:=false;
  SpinLock(lock);
  try
   for i:=0 to count-1 do
    if data[i]=obj then begin
     dec(count);
     if i<count then begin
      if keepOrder then
       move(data[i+1],data[i],(count-i)*sizeof(pointer))
      else
       data[i]:=data[count];
     end;
     data[count]:=nil;
     result:=true;
     break;
    end;
  finally
   SpinUnlock(lock);
  end;
 end;

function TObjectList.Add(list:TObjectList):boolean;
var
  items:TObjectArray;
  obj:TObject;
begin
  result:=true;
  items:=list.GetAll;
  for obj in items do
    if not Add(obj) then
      result:=false;
end;

procedure TObjectList.Clear(freeObjects:boolean=false);
 begin
  if initialized='' then Init;
  if freeObjects then begin
   FreeAll;
   exit;
  end;
  SpinLock(lock);
  try
   count:=0;
   SetLength(data,32);
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TObjectList.FreeAll;
 var
  list:TObjectArray;
  obj:TObject;
 begin
  if initialized='' then exit;
  SpinLock(lock);
  try
   list:=copy(data,0,count);
   count:=0;
   SetLength(data,32);
  finally
   SpinUnlock(lock);
  end;
  for obj in list do
   obj.Free;
 end;

function TObjectList.Get(index:cardinal):TObject;
 begin
  if initialized='' then exit(nil);
  SpinLock(lock);
  try
   if index<cardinal(count) then result:=data[index]
    else result:=nil;
  finally
   SpinUnlock(lock);
  end;
 end;

function TObjectList.GetAll:TObjectArray;
 begin
  if initialized='' then exit(nil);
  SpinLock(lock);
  try
   result:=data;
   SetLength(result,count);
  finally
   SpinUnlock(lock);
  end;
 end;

procedure TObjectList.Init;
 begin
  lock:=0;
  count:=0;
  SetLength(data,32);
  initialized:=_INITIALIZED_;
 end;

end.

