program zCaption_Studio;
{ zCaption Studio - single-window LCL demo for the zCaption-LF service. }
{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCaptionStudio.Form;
{$R *.res}

var
  StudioForm: TzCaptionStudioForm;
begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'zCaption Studio';
  Application.CreateForm(TzCaptionStudioForm, StudioForm);
  Application.Run;
  ExitCode := GDemoExitCode;
end.