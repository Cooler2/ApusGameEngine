program UILab;
{$APPTYPE GUI}
 uses
  {$IFDEF FPC}{$IFDEF UNIX}cthreads,{$ENDIF}{$ENDIF}
  UILabApp in 'UILabApp.pas';

begin
 application:=TUILabApp.Create;
 application.Prepare;
 application.Run;
 application.Free;
end.
