unit ManagerMain;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses Classes, SysUtils, Forms, Controls, Dialogs, StdCtrls, ExtCtrls, ComCtrls,
  FileAssMenu, FAMenuCore, FATypes;

type
  { A list of file manager menu entries, kept in an ini file, each put on the
    system or taken off it with one TFileAssMenu. }
  TManagerForm = class(TForm)
    FileAssMenu: TFileAssMenu;
    EntryList: TListBox;
    EntriesLabel, CaptionLabel, ProgramLabel, ArgumentsLabel, HintLabel, ExtensionsLabel: TLabel;
    LinuxIconLabel, WindowsIconLabel, MenuIDLabel, ShowOnLabel, SystemLabel, StatusLabel: TLabel;
    CaptionEdit, ProgramEdit, ArgumentsEdit, HintEdit, ExtensionsEdit: TEdit;
    LinuxIconEdit, WindowsIconEdit, MenuIDEdit: TEdit;
    OnFolderBox, InsideFolderBox, OnFilesBox: TCheckBox;
    BrowseButton, NewButton, SaveButton, InstallButton, UninstallButton, DeleteButton: TButton;
    RefreshButton, RemoveButton: TButton;
    EntriesPanel, EditPanel, ButtonPanel, SystemPanel, SystemButtons: TPanel;
    SystemList: TListView;
    Splitter: TSplitter;
    OpenDialog: TOpenDialog;
    procedure FormCreate(Sender: TObject);
    procedure EntryListSelectionChange(Sender: TObject; User: boolean);
    procedure BrowseButtonClick(Sender: TObject);
    procedure NewButtonClick(Sender: TObject);
    procedure SaveButtonClick(Sender: TObject);
    procedure InstallButtonClick(Sender: TObject);
    procedure UninstallButtonClick(Sender: TObject);
    procedure DeleteButtonClick(Sender: TObject);
    procedure RefreshButtonClick(Sender: TObject);
    procedure RemoveButtonClick(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    Entries: TStringList;
    function SettingsFile: string;
    procedure LoadEntries;
    procedure SaveEntries;
    procedure ShowEntry(Index: integer);
    procedure EditorToMenu;
    function EditorToText: string;
    procedure TextToMenu(const Settings: string);
    procedure ListEntries;
    procedure ListSystem;
    procedure Say(const Outcome: TFileAssResult);
  end;

var
  ManagerForm: TManagerForm;

implementation

uses IniFiles;

{$R *.lfm}

{ Each entry is kept as Name=Value lines, the published properties of
  TFileAssMenu that the editor shows. }
const
  Keys: array[0..8] of string = ('Caption', 'ExecutablePath', 'Arguments', 'Hint', 'ShowOn', 'FileExtensions', 'LinuxIcon', 'WindowsIcon', 'MenuID');

function PlacesText(Places: TFileAssMenuPlaces): string;
begin
  Result := '';
  if fmpFolder in Places then Result := Result + 'folder,';
  if fmpInsideFolder in Places then Result := Result + 'inside,';
  if fmpFile in Places then Result := Result + 'files,';
end;

function TextPlaces(const Text: string): TFileAssMenuPlaces;
begin
  Result := [];
  if Pos('folder,', Text) > 0 then Include(Result, fmpFolder);
  if Pos('inside,', Text) > 0 then Include(Result, fmpInsideFolder);
  if Pos('files,', Text) > 0 then Include(Result, fmpFile);
end;

procedure TManagerForm.FormCreate(Sender: TObject);
begin
  Entries := TStringList.Create;
  LoadEntries;
  ListEntries;
  if EntryList.Count > 0 then EntryList.ItemIndex := 0
  else
    NewButtonClick(nil);
  ListSystem;
end;

procedure TManagerForm.FormDestroy(Sender: TObject);
begin
  Entries.Free;
end;

function TManagerForm.SettingsFile: string;
begin
  Result := GetAppConfigDir(False) + 'menus.ini';
end;

{ Each item of Entries is one entry's settings, as Name=Value lines. }
procedure TManagerForm.LoadEntries;
var
  Ini: TIniFile;
  Sections: TStringList;
  Section, Settings: string;
  Key: string;
begin
  Entries.Clear;
  if not FileExists(SettingsFile) then Exit;
  Ini := TIniFile.Create(SettingsFile);
  Sections := TStringList.Create;
  try
    Ini.ReadSections(Sections);
    for Section in Sections do
    begin
      Settings := '';
      for Key in Keys do Settings := Settings + Key + '=' + Ini.ReadString(Section, Key, '') + LineEnding;
      Entries.Add(Settings);
    end;
  finally
    Sections.Free;
    Ini.Free;
  end;
end;

procedure TManagerForm.SaveEntries;
var
  Ini: TIniFile;
  Values: TStringList;
  I: integer;
  Key: string;
begin
  ForceDirectories(ExtractFileDir(SettingsFile));
  DeleteFile(SettingsFile);
  Ini := TIniFile.Create(SettingsFile);
  Values := TStringList.Create;
  try
    for I := 0 to Entries.Count - 1 do
    begin
      Values.Text := Entries[I];
      for Key in Keys do Ini.WriteString('Entry' + IntToStr(I + 1), Key, Values.Values[Key]);
    end;
    Ini.UpdateFile;
  finally
    Values.Free;
    Ini.Free;
  end;
end;

{ The component takes an entry's settings; nothing reaches the system
  until Install. }
procedure TManagerForm.TextToMenu(const Settings: string);
var
  Values: TStringList;
begin
  Values := TStringList.Create;
  try
    Values.Text := Settings;
    FileAssMenu.Caption := Values.Values['Caption'];
    FileAssMenu.ExecutablePath := Values.Values['ExecutablePath'];
    FileAssMenu.Arguments := Values.Values['Arguments'];
    FileAssMenu.Hint := Values.Values['Hint'];
    FileAssMenu.ShowOn := TextPlaces(Values.Values['ShowOn']);
    FileAssMenu.FileExtensions := Values.Values['FileExtensions'];
    FileAssMenu.LinuxIcon := Values.Values['LinuxIcon'];
    FileAssMenu.WindowsIcon := Values.Values['WindowsIcon'];
    FileAssMenu.MenuID := Values.Values['MenuID'];
  finally
    Values.Free;
  end;
end;

function TManagerForm.EditorToText: string;
var
  Places: TFileAssMenuPlaces;
begin
  Places := [];
  if OnFolderBox.Checked then Include(Places, fmpFolder);
  if InsideFolderBox.Checked then Include(Places, fmpInsideFolder);
  if OnFilesBox.Checked then Include(Places, fmpFile);
  Result := 'Caption=' + Trim(CaptionEdit.Text) + LineEnding + 'ExecutablePath=' + Trim(ProgramEdit.Text) + LineEnding +
    'Arguments=' + ArgumentsEdit.Text + LineEnding + 'Hint=' + HintEdit.Text + LineEnding + 'ShowOn=' + PlacesText(Places) + LineEnding +
    'FileExtensions=' + ExtensionsEdit.Text + LineEnding + 'LinuxIcon=' + Trim(LinuxIconEdit.Text) + LineEnding +
    'WindowsIcon=' + Trim(WindowsIconEdit.Text) + LineEnding + 'MenuID=' + Trim(MenuIDEdit.Text) + LineEnding;
end;

procedure TManagerForm.EditorToMenu;
begin
  TextToMenu(EditorToText);
end;

procedure TManagerForm.ShowEntry(Index: integer);
var
  Values: TStringList;
  Places: TFileAssMenuPlaces;
begin
  Values := TStringList.Create;
  try
    if (Index >= 0) and (Index < Entries.Count) then Values.Text := Entries[Index]
    else
      Values.Text := 'ShowOn=folder,inside,';
    CaptionEdit.Text := Values.Values['Caption'];
    ProgramEdit.Text := Values.Values['ExecutablePath'];
    ArgumentsEdit.Text := Values.Values['Arguments'];
    HintEdit.Text := Values.Values['Hint'];
    Places := TextPlaces(Values.Values['ShowOn']);
    OnFolderBox.Checked := fmpFolder in Places;
    InsideFolderBox.Checked := fmpInsideFolder in Places;
    OnFilesBox.Checked := fmpFile in Places;
    ExtensionsEdit.Text := Values.Values['FileExtensions'];
    LinuxIconEdit.Text := Values.Values['LinuxIcon'];
    WindowsIconEdit.Text := Values.Values['WindowsIcon'];
    MenuIDEdit.Text := Values.Values['MenuID'];
  finally
    Values.Free;
  end;
end;

{ Each entry with whether it is on the system now. }
procedure TManagerForm.ListEntries;
const
  States: array[TFileAssStatus] of string = ('not installed', 'installed', 'out of date', 'unavailable', 'cannot check');
var
  I, Selected: integer;
begin
  Selected := EntryList.ItemIndex;
  EntryList.Items.BeginUpdate;
  try
    EntryList.Clear;
    for I := 0 to Entries.Count - 1 do
    begin
      TextToMenu(Entries[I]);
      EntryList.Items.Add(FileAssMenu.Caption + '  (' + States[FileAssMenu.GetStatus] + ')');
    end;
  finally
    EntryList.Items.EndUpdate;
  end;
  if Selected < EntryList.Count then EntryList.ItemIndex := Selected;
end;

{ Every entry FileAss has put on this system, by this program or another. }
procedure TManagerForm.ListSystem;
var
  Items: TFileAssMenuInfos;
  Outcome: TFileAssResult;
  I: integer;
begin
  SystemList.Items.BeginUpdate;
  try
    SystemList.Clear;
    Outcome := FileAssMenuList(Items);
    if not Outcome.Succeeded then Say(Outcome);
    for I := 0 to High(Items) do
      with SystemList.Items.Add do
      begin
        Caption := Items[I].Caption;
        SubItems.Add(Items[I].InstalledIn);
        SubItems.Add(Items[I].MenuID);
      end;
  finally
    SystemList.Items.EndUpdate;
  end;
end;

procedure TManagerForm.Say(const Outcome: TFileAssResult);
begin
  StatusLabel.Caption := Outcome.Message;
end;

procedure TManagerForm.EntryListSelectionChange(Sender: TObject; User: boolean);
begin
  ShowEntry(EntryList.ItemIndex);
end;

procedure TManagerForm.BrowseButtonClick(Sender: TObject);
begin
  if ProgramEdit.Text <> '' then OpenDialog.InitialDir := ExtractFileDir(ProgramEdit.Text);
  if OpenDialog.Execute then ProgramEdit.Text := OpenDialog.FileName;
end;

procedure TManagerForm.NewButtonClick(Sender: TObject);
begin
  EntryList.ItemIndex := -1;
  ShowEntry(-1);
  // only when clicked; at startup the form must not take the keyboard
  if Sender <> nil then CaptionEdit.SetFocus;
  StatusLabel.Caption := 'Fill in the entry, then Save and Install.';
end;

procedure TManagerForm.SaveButtonClick(Sender: TObject);
var
  Outcome: TFileAssResult;
  Index: integer;
begin
  EditorToMenu;
  Outcome := FileAssMenu.Validate;
  Say(Outcome);
  if not Outcome.Succeeded then Exit;
  Index := EntryList.ItemIndex;
  if Index < 0 then Index := Entries.Add(EditorToText)
  else
    Entries[Index] := EditorToText;
  SaveEntries;
  ListEntries;
  EntryList.ItemIndex := Index;
  StatusLabel.Caption := 'Saved. Install puts it in the file manager''s menu.';
end;

procedure TManagerForm.InstallButtonClick(Sender: TObject);
begin
  SaveButtonClick(nil);
  if EntryList.ItemIndex < 0 then Exit;
  EditorToMenu;
  Say(FileAssMenu.Install);
  ListEntries;
  ListSystem;
end;

procedure TManagerForm.UninstallButtonClick(Sender: TObject);
begin
  EditorToMenu;
  Say(FileAssMenu.Uninstall);
  ListEntries;
  ListSystem;
end;

procedure TManagerForm.DeleteButtonClick(Sender: TObject);
var
  Index: integer;
begin
  Index := EntryList.ItemIndex;
  if Index < 0 then Exit;
  if MessageDlg('Delete "' + CaptionEdit.Text + '" from the list? It is taken out of the file manager too.', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
    Exit;
  TextToMenu(Entries[Index]);
  Say(FileAssMenu.Uninstall);
  Entries.Delete(Index);
  SaveEntries;
  ListEntries;
  ListSystem;
  if EntryList.Count > 0 then EntryList.ItemIndex := 0
  else
    ShowEntry(-1);
end;

procedure TManagerForm.RefreshButtonClick(Sender: TObject);
begin
  ListEntries;
  ListSystem;
  StatusLabel.Caption := Format('%d entries on this system.', [SystemList.Items.Count]);
end;

procedure TManagerForm.RemoveButtonClick(Sender: TObject);
begin
  if SystemList.Selected = nil then Exit;
  if MessageDlg('Take "' + SystemList.Selected.Caption + '" out of the file manager?', mtConfirmation, [mbYes, mbNo], 0) <> mrYes then Exit;
  Say(FileAssMenuRemove(SystemList.Selected.SubItems[1]));
  ListEntries;
  ListSystem;
end;

end.
