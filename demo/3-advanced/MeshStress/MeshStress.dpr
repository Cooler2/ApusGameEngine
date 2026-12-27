program MeshStress;
{$APPTYPE GUI}
 uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  MeshStressApp in 'MeshStressApp.pas';


begin
 application:=TMainApp.Create;
 application.Prepare;
 application.Run;
 application.Free;
end.
