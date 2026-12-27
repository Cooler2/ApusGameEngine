program WindowLab;
{$APPTYPE GUI}
 uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  WindowLabApp in 'WindowLabApp.pas';

begin
 application:=TWindowLabApp.Create;
 application.Prepare;
 application.Run;
 application.Free;
end.
