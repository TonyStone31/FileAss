unit FARegister;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses Classes, FileAssMan, FileAssInstance, FileAssMenu, ComponentEditors, FAComponentEditor, LResources;

procedure Register;

implementation

procedure Register;
begin
  RegisterComponents('FileAss', [TFileAssMan, TFileAssInstance, TFileAssMenu]);
  RegisterComponentEditor(TFileAssMan, TFileAssComponentEditor);
  RegisterComponentEditor(TFileAssMenu, TFileAssMenuComponentEditor);
end;

initialization
  {$I resources/FileAssPalette.lrs}
end.
