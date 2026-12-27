program ModelMaterials;
{$APPTYPE GUI}

uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  ModelMaterialsApp;

begin
  RunModelMaterials;
end.
