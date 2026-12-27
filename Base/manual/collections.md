# Collections and ownership

[Base manual](../README.md) · [API reference](../foundation_api_ref.md#data-structures-and-binary-buffers) · [Values and text](foundation.md) · [Buffers and files](storage.md)

Start with how you will read the data. A renderer may walk all visible
items every frame. A loader may need to find one item by name. Keeping
an ordered array and a separate index lets each operation use the
representation that suits it.

| Access pattern | Type | Important choice |
|---|---|---|
| Known final count, direct indexing | Pascal dynamic array | Allocate once with `SetLength`. |
| Small list with search and insertion | [Apus.Types.TArray<T>](../Apus.Types.pas) | `Remove` preserves order by default. Qualify the type when the RTL also defines `TArray`. |
| Many appends, reuse each frame | [TGrowArray<T>](../Apus.Containers.pas) | Reserve space and iterate up to `Count-1`. |
| Lookup by a name or an integer ID | [THashMap<T>, THashMapNum<T>](../Apus.HashMaps.pas) | Decide how to handle missing and duplicate keys. |
| Ordered handoff with a fixed memory budget | [TGenQueue<T>](../Apus.Containers.pas) | Decide how to handle a full queue. |
| Pending requests whose importance changes | [TPriorityQueue](../Apus.Containers.pas) | Put the priority in `TDataItem.value` and use `UpdatePriorities` to recalculate. |

## Keep an index into a growing array

```pascal
program NameIndex;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Core,Apus.Containers,Apus.HashMaps;

var
  names:TGrowArray<String8>;
  index:THashMap<integer>;
  slot:integer;
begin
  names.Reserve(100);
  index.Init(100);
  slot:=names.Add('Terrain');
  index.Put(names.items[slot],slot);
  if index.Get('terrain',slot) then
    WriteLn(slot,' ',names.items[slot]);
end.
```

This prints `0 Terrain`. The index survives a reallocation because it
stores an integer. A pointer from `ItemPtr` could become invalid at the
next growth. If you reorder or remove elements, update the index as part
of the same operation. Handle duplicate names before appending if each
name should correspond to exactly one entry.

`TGrowArray` separates count from capacity. `Length(names.items)` includes
spare slots. `Clear` releases managed values and keeps capacity for the
next batch. `Clear(true)` releases the storage too. Pass the record by
`var` to a routine that fills it. Assignment shares the backing array
while copying the counters, so two independently modified copies can
overwrite each other's data.

## Decide what a key means

`THashMap<T>` accepts nonempty `String8` keys. It folds ASCII letters for
comparison. This is useful for command names. It can merge distinct paths
on a case-sensitive filesystem and does not provide Unicode case folding.
`THashMapNum<T>` uses `int64` keys.

`Put` replaces the value for an existing key. `Get(key,value)` returns a
Boolean, so a stored zero can be distinguished from absence. `GetDef`
supplies a fallback. `Remove` drops one mapping. Call `Init` before sharing a map between
threads. Lazy initialization on the first `Put` assumes a single owner.
Individual lookups and updates take a lock. Read the public `count` field
only when no writer can modify the map.
Protect a read followed by a write as a single operation if other threads
can intervene. The same applies to the array and index above.

## Bound a queue

`TGenQueue<T>.Init(n)` allocates a ring with one reserved slot. To hold
64 pending items, pass 65. `Add` returns false when full. A telemetry
producer might drop one sample and count the loss. A file importer needs
to pause or retry. Use `Get(item)` and act on its Boolean result. Checking
`Empty` first leaves a race with other consumers. The parameterless `Get`
raises `EWarning` on an empty queue.

A successful `Get` transfers the item to the caller and drops the queue's
reference. For managed types, `Clear` temporarily retains the pending items
so that interface destructors run after the queue is unlocked. Clearing a
queue of integers or pointers only resets the cursors. For tasks that need
worker threads, cancellation and completion, see [background work](runtime.md).

## Give objects one owner

A Pascal object reference in a map or array leaves object lifetime to the
caller. For an owning [TObjectList](../Apus.Containers.pas), add each
object once and use `FreeAll` or `Clear(true)` when finished. `Clear`
alone drops the references. `Remove(obj)` can change the order unless
you pass `true` for `keepOrder`. Remove borrowed references from other
indexes before destroying an object.

[`TNamedObject`](../Apus.Classes.pas) is a base class for objects that
participate in name lookup. A subclass must supply a registry through
`ClassHash` for `FindByName` to work. Merely assigning `name` to a plain
`TNamedObject` does not create a global registry. A private map is usually
simpler when names only have meaning within one document.

For registered objects, assigning a name already in use raises `EWarning`
and preserves the old registration. Empty names and names starting with
`_` are private. Serialize changes to names and object lifetimes with
other users of the registry. A lookup returns a borrowed object.
