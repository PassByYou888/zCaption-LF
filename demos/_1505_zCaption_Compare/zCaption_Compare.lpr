program zCaption_Compare;
{ zCaption Compare - side-by-side captioning model demo for the zCaption-LF service. }
{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  Interfaces, Forms, zCaptionCompare.Form;

var
  CompareForm: TzCaptionCompareForm;
begin
  RequireDerivedFormResource := False;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'zCaption Compare';
  Application.CreateForm(TzCaptionCompareForm, CompareForm);
  Application.Run;
  ExitCode := GDemoExitCode;
end.