unit FAComponentEditor;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses Classes, SysUtils, ComponentEditors;

type
  TFileAssComponentEditor = class(TComponentEditor)
  public
    function GetVerbCount: integer; override;
    function GetVerb(Index: integer): string; override;
    procedure ExecuteVerb(Index: integer); override;
  end;

  { Right-click on a TFileAssMenu in the form designer.  It checks and
    previews; installing is left to the running program. }
  TFileAssMenuComponentEditor = class(TComponentEditor)
  public
    function GetVerbCount: integer; override;
    function GetVerb(Index: integer): string; override;
    procedure ExecuteVerb(Index: integer); override;
  end;

implementation

uses Forms, Controls, StdCtrls, Dialogs, PropEdits, FileAssMan, FileAssMenu, FATypes;

procedure ShowText(const Title: string; Text: TStrings);
var
  PreviewForm: TForm;
  Memo: TMemo;
begin
  PreviewForm := TForm.CreateNew(nil);
  try
    PreviewForm.Caption := Title;
    PreviewForm.SetBounds(0, 0, 800, 560);
    PreviewForm.Position := poScreenCenter;
    Memo := TMemo.Create(PreviewForm);
    Memo.Parent := PreviewForm;
    Memo.Align := alClient;
    Memo.ReadOnly := True;
    Memo.WordWrap := False;
    Memo.ScrollBars := ssAutoBoth;
    Memo.Lines.Assign(Text);
    PreviewForm.ShowModal;
  finally
    PreviewForm.Free;
  end;
end;

function TFileAssComponentEditor.GetVerbCount: integer;
begin
  Result := 5;
end;

function TFileAssComponentEditor.GetVerb(Index: integer): string;
begin
  case Index of
    0: Result := 'Edit File Types...';
    1: Result := 'Validate Configuration...';
    2: Result := 'Preview What Gets Registered...';
    3: Result := 'Export Files for an Installer...';
    4: Result := 'About FileAss...';
    else
      Result := '';
  end;
end;

procedure TFileAssComponentEditor.ExecuteVerb(Index: integer);
var
  Manager: TFileAssMan;
  Outcome: TFileAssResult;
  DirectoryDialog: TSelectDirectoryDialog;
  PreviewForm: TForm;
  Memo: TMemo;
  Text: TStringList;
begin
  Manager := TFileAssMan(Component);
  case Index of
    0: EditCollection(Manager, Manager.FileTypes, 'FileTypes');
    1: begin
      Outcome := Manager.Validate;
      ShowMessage(Outcome.Message);
    end;
    2: begin
      Text := TStringList.Create;
      try
        Outcome := Manager.PreviewNativeRegistration(Text);
        if not Outcome.Succeeded then
        begin
          ShowMessage(Outcome.Message);
          Exit;
        end;
        PreviewForm := TForm.CreateNew(nil);
        try
          PreviewForm.Caption := 'What FileAss would register';
          PreviewForm.SetBounds(0, 0, 800, 560);
          PreviewForm.Position := poScreenCenter;
          Memo := TMemo.Create(PreviewForm);
          Memo.Parent := PreviewForm;
          Memo.Align := alClient;
          Memo.ReadOnly := True;
          Memo.WordWrap := False;
          Memo.ScrollBars := ssAutoBoth;
          Memo.Lines.Assign(Text);
          PreviewForm.ShowModal;
        finally
          PreviewForm.Free;
        end;
      finally
        Text.Free;
      end;
    end;
    3: begin
      DirectoryDialog := TSelectDirectoryDialog.Create(nil);
      try
        DirectoryDialog.Title := 'Choose an empty folder for the exported files';
        if DirectoryDialog.Execute then
        begin
          Outcome := Manager.GenerateDeploymentFiles(DirectoryDialog.FileName);
          ShowMessage(Outcome.Message);
        end;
      finally
        DirectoryDialog.Free;
      end;
    end;
    4: ShowMessage('FileAss' + LineEnding + 'Copyright (c) 2026 Tony Stone' + LineEnding + '0BSD license' + LineEnding +
        'Registers your program for its file types. Which program is the default stays the user''s choice.');
  end;
end;

function TFileAssMenuComponentEditor.GetVerbCount: integer;
begin
  Result := 3;
end;

function TFileAssMenuComponentEditor.GetVerb(Index: integer): string;
begin
  case Index of
    0: Result := 'Validate Settings...';
    1: Result := 'Preview What Gets Installed...';
    2: Result := 'About FileAss Menus...';
    else
      Result := '';
  end;
end;

procedure TFileAssMenuComponentEditor.ExecuteVerb(Index: integer);
var
  Menu: TFileAssMenu;
  Outcome: TFileAssResult;
  Text: TStringList;
begin
  Menu := TFileAssMenu(Component);
  case Index of
    0: ShowMessage(Menu.Validate.Message);
    1: begin
      Text := TStringList.Create;
      try
        Outcome := Menu.Preview(Text);
        if Outcome.Succeeded then
        begin
          Text.Insert(0, Outcome.Message);
          Text.Insert(1, '');
          ShowText('What Install would put on this system', Text);
        end
        else
          ShowMessage(Outcome.Message);
      finally
        Text.Free;
      end;
    end;
    2: ShowMessage('FileAss menus' + LineEnding + 'Copyright (c) 2026 Tony Stone' + LineEnding + '0BSD license' + LineEnding +
        'Adds an entry to the file manager''s right-click menu that starts a program. Nothing changes on the system until the program calls Install.');
  end;
end;

end.
