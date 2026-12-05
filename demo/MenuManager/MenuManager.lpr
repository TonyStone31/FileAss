program MenuManager;
{$mode objfpc}{$H+}{$codepage utf8}
{$ifdef windows}{$apptype gui}{$endif}

uses
  Interfaces,
  Forms,
  ManagerMain;

begin
  RequireDerivedFormResource := True;
  Application.Initialize;
  Application.CreateForm(TManagerForm, ManagerForm);
  Application.Run;
end.
