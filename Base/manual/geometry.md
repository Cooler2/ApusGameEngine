# Geometry, picking and interpolation

[Base manual](../README.md) · [Storage](storage.md) · [CPU images](images.md)

A map editor needs distances to lines, a viewer needs to pick a face and
a simulator needs to reject objects outside the camera view. These are
CPU calculations. The same code can run in a console test with known
coordinates.

## Pick a line on a map

Use [Apus.Geom2D](../Apus.Geom2D.pas) for points, vectors, rectangles,
segments and affine transforms. To select a path with a four-pixel
tolerance, put its endpoints and the cursor in the same pixel space.
Compare the squared distance to 16. For a polyline, keep the segment
with the smallest qualifying distance.

```pascal
program PickLine;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Geom2D;

var
  edge:TSegment2;
  cursor,nearest:TVec2d;
  t:double;
begin
  edge:=TSegment2.Init(0,0,10,0);
  cursor:=TVec2d.Init(12,2);
  if edge.Distance2(cursor)<=16 then begin
    nearest:=edge.ClosestPoint(cursor,t);
    WriteLn(nearest.x:0:0,' ',nearest.y:0:0,' ',t:0:1);
  end;
end.
```

The closest point is `(10,0)` and `t` is 1. `ClosestPoint` clamps to
the segment. For an infinite guide line, `ProjectPoint` gives the
unclamped parameter (1.2 here) and signed deviation. A zero-length
segment yields the first endpoint and `t=0`. See [2D tests](../tests/TestGeom2D.dpr).

`TVec2` and `TVec3` store single-precision coordinates. Their `d` variants
use doubles. Prefer doubles when small differences between large world
coordinates matter. Convert to local coordinates before narrowing to
singles for rendering. Use `TryNormalize` when two points can coincide
and handle a false result before using the direction.

## Pick a surface in 3D

Build a [bounding box](../Apus.Spatial.pas) once with `Clear` followed
by `IncludePoint` for each vertex. Boxes can be combined with `IncludeBox`.
A ray that misses the box also misses every enclosed triangle.

```pascal
program PickBox;
{$APPTYPE CONSOLE}
uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  Apus.Geom3D,Apus.Spatial;

var
  box:TBBox3;
  ray:TRay;
  entry,leave:single;
begin
  box:=TBBox3.Init(TVec3.Init(-1,-1,4),TVec3.Init(1,1,6));
  ray:=TRay.Init(TVec3.Init(0,0,0),TVec3.Init(0,0,1));
  if ray.IntersectsBox(box,entry,leave) then
    WriteLn(entry:0:0,' ',leave:0:0);
end.
```

The ray enters at 4 and leaves at 6. `TRay.Init` stores the direction
as supplied. Normalize it first to interpret distances in scene units.
When the origin lies inside a box the entry parameter can be negative.

For a surviving mesh, call `ray.IntersectsTriangle(a,b,c,t,u,v)` and
keep the closest forward hit. The weights of the three vertices are
`1-u-v`, `u` and `v`. Use them to interpolate texture coordinates or
vertex colors. Test in one coordinate system. If each object has its own
scale and you normalize transformed rays, compare hit positions back in
world space. The [spatial tests](../tests/TestSpatial.dpr) also cover
spheres, planes and frusta.

## Compose transforms

[Apus.Geom3D](../Apus.Geom3D.pas) uses row vectors. Applying the model
transform, then the view, then the projection gives
`mvp:=model*view*projection`. The engine's OpenGL path uses the same
bytes with column vectors in GLSL. Transposing again on the CPU would
change the result. See [matrix tests](../tests/TestGeom3D.dpr).

Build `TFrustum` with `InitFromMVP` and call `IntersectsBox` or
`IntersectsSphere` to discard objects outside the view. A frustum from
`view*projection` accepts world-space bounds. Including the model matrix
lets you use the model's local box. Passing the test means the object
may be visible. It can still be hidden by another object.

[Apus.VertexLayout](../Apus.VertexLayout.pas) describes how attributes
are packed in a vertex. For a record containing a position, normal and UV
in that order, start with `TVertexLayout.Create([vcPosition3d,vcNormal,vcUV1])`.
Check offsets and stride against the actual record before uploading.
[Meshes and cameras](../../manual/meshes.md) covers the rendering side.

## Choose how a value moves

For a known fraction use `Lerp` from [Apus.Core](../Apus.Core.pas), or
`TQuat.Slerp` for rotations. For a changing target, such as a panel
that can reverse direction mid-slide, keep a
[TTweening](../Apus.Tweenings.pas) in the owning object. Call
`Assign` for the starting value, `Animate(target,durationMs)` when the
target changes and read `Value` every frame. Reissuing the command each
frame restarts the motion.

For two to four packed `single` components, initialize with
`Assign(vector,count)`, then use `AnimateVec` and `GetValue` with the
same layout. See [interruption tests](../tests/TestTweenings.dpr) and
[scene integration](../../manual/scenes.md#animate-a-value-between-updates).
