unit FAMenuWindows;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses Classes, SysUtils, Windows, Registry, ShlObj, FATypes, FAFormats, FAMenuCore, FAWindows;

type
  { Windows: shell verbs under HKEY_CURRENT_USER\Software\Classes - on
    Directory for a folder, Directory\Background for the inside of one, and
    on * or SystemFileAssociations\<extension> for files.  Each verb is a key
    named after the MenuID and carries a FileAssOwner value, and a key
    without this entry's is left alone. }
  TFileAssMenuWindowsBackend = class(TFileAssMenuBackend)
  private
    procedure BuildEntries(Menu: TFileAssMenuManager; Entries: TFileAssResources);
    procedure OwnedKeys(Reg: TRegistry; const ID: utf8string; Keys: TStrings);
  public
    function Install(Menu: TFileAssMenuManager): TFileAssResult; override;
    function Uninstall(const MenuID: utf8string): TFileAssResult; override;
    function GetStatus(Menu: TFileAssMenuManager; out Diagnostic: TFileAssResult): TFileAssStatus; override;
    function Preview(Menu: TFileAssMenuManager; Text: TStrings): TFileAssResult; override;
    function List(out Items: TFileAssMenuInfos): TFileAssResult; override;
  end;

implementation

const
  ClassesKey = 'Software\Classes\';
  OwnerMark = 'FileAssOwner';
  ExtensionsKey = 'SystemFileAssociations';
  Parents: array[0..2] of string = ('Directory\shell\', 'Directory\Background\shell\', '*\shell\');

procedure SplitEntry(const Path: utf8string; out Key, Name: utf8string);
var
  Tab: integer;
begin
  Tab := Pos(#9, Path);
  Key := Copy(Path, 1, Tab - 1);
  Name := Copy(Path, Tab + 1, MaxInt);
end;

procedure TFileAssMenuWindowsBackend.BuildEntries(Menu: TFileAssMenuManager; Entries: TFileAssResources);
var
  ID, Command, Icon: utf8string;
  Arguments: TStringList;
  Extension: utf8string;
  I: integer;

  procedure Verb(const Key, Token: utf8string);
  begin
    Entries.AddFile(ClassesKey + Key + #9, Menu.Caption);
    Entries.AddFile(ClassesKey + Key + #9 + 'Icon', Icon);
    Entries.AddFile(ClassesKey + Key + #9 + OwnerMark, ID);
    Entries.AddFile(ClassesKey + Key + '\command' + #9, Command + ' "' + Token + '"');
  end;

begin
  ID := Menu.InstalledID;
  Arguments := TStringList.Create;
  try
    FileAssParseArguments(Menu.Arguments, Arguments);
    Command := FileAssWindowsArgument(Menu.Executable);
    for I := 0 to Arguments.Count - 1 do Command := Command + ' ' + FileAssWindowsArgument(Arguments[I]);
  finally
    Arguments.Free;
  end;
  // a plain file name becomes "full path",0; a resource reference is taken as written
  Icon := Menu.WindowsIcon;
  if Icon = '' then Icon := FileAssWindowsArgument(Menu.Executable) + ',0'
  else if (Pos(',', Icon) = 0) and (Pos('"', Icon) = 0) then
  begin
    if (ExtractFileDrive(Icon) = '') and (Copy(Icon, 1, 2) <> '\\') then
      Icon := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(Menu.Executable)) + Icon);
    Icon := FileAssWindowsArgument(Icon) + ',0';
  end;
  // %1 is the item clicked; %V is the folder whose empty space was clicked
  if fmpFolder in Menu.ShowOn then Verb(Parents[0] + ID, '%1');
  if fmpInsideFolder in Menu.ShowOn then Verb(Parents[1] + ID, '%V');
  if fmpFile in Menu.ShowOn then
  begin
    if Menu.ExtensionList = nil then Verb(Parents[2] + ID, '%1')
    else
      for Extension in Menu.ExtensionList do Verb(ExtensionsKey + '\' + Extension + '\shell\' + ID, '%1');
  end;
end;

{ Every verb key of this ID that carries its mark, below Software\Classes. }
procedure TFileAssMenuWindowsBackend.OwnedKeys(Reg: TRegistry; const ID: utf8string; Keys: TStrings);
var
  Names: TStringList;
  Parent, Key, Mark: utf8string;
  I: integer;
begin
  for Parent in Parents do
    if ReadValue(Reg, ClassesKey + Parent + ID, OwnerMark, Mark) and (Mark = ID) then Keys.Add(Parent + ID);
  Names := TStringList.Create;
  try
    if Reg.OpenKeyReadOnly(UTF8Decode(ClassesKey + ExtensionsKey)) then
    begin
      Reg.GetKeyNames(Names);
      Reg.CloseKey;
    end;
    for I := 0 to Names.Count - 1 do
    begin
      Key := ExtensionsKey + '\' + utf8string(Names[I]) + '\shell\' + ID;
      if ReadValue(Reg, ClassesKey + Key, OwnerMark, Mark) and (Mark = ID) then Keys.Add(Key);
    end;
  finally
    Names.Free;
  end;
end;

procedure RemoveKeys(Reg: TRegistry; Keys: TStrings);
var
  I: integer;
  Key: utf8string;
begin
  for I := 0 to Keys.Count - 1 do
  begin
    Key := Keys[I];
    DeleteTree(Reg, ClassesKey + Key);
    // SystemFileAssociations\.ext\shell, then .ext, if this entry was all they held
    if Pos(ExtensionsKey + '\', Key) = 1 then
      if PruneKey(Reg, ClassesKey + ExtractFileDir(Key)) then PruneKey(Reg, ClassesKey + ExtractFileDir(ExtractFileDir(Key)));
  end;
end;

function TFileAssMenuWindowsBackend.Install(Menu: TFileAssMenuManager): TFileAssResult;
var
  Reg: TRegistry;
  Entries: TFileAssResources;
  Old: TStringList;
  I: integer;
  Key, Name, Mark: utf8string;
begin
  Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
  Entries := TFileAssResources.Create;
  Old := TStringList.Create;
  try
    try
      Reg.RootKey := HKEY_CURRENT_USER;
      BuildEntries(Menu, Entries);
      // a verb of this name that something else made is not ours to take over
      for I := 0 to Entries.Count - 1 do
      begin
        SplitEntry(Entries[I].Path, Key, Name);
        if (Name = OwnerMark) and Reg.KeyExists(UTF8Decode(Key)) and not (ReadValue(Reg, Key, OwnerMark, Mark) and (Mark = Menu.InstalledID)) then
          raise Exception.Create('This registry key belongs to something else: ' + Key);
      end;
      // start clean, so a place or an extension dropped since last time leaves nothing behind
      OwnedKeys(Reg, Menu.InstalledID, Old);
      RemoveKeys(Reg, Old);
      for I := 0 to Entries.Count - 1 do
      begin
        SplitEntry(Entries[I].Path, Key, Name);
        if not Reg.OpenKey(UTF8Decode(Key), True) then RaiseLastOSError(Reg.LastError);
        try
          Reg.WriteString(UTF8Decode(Name), UTF8Decode(Entries[I].Contents));
        finally
          Reg.CloseKey;
        end;
      end;
      SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nil, nil);
      Result := FileAssResult(farSuccess, '"' + Menu.Caption + '" is added to the Explorer menu.');
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    Old.Free;
    Entries.Free;
    Reg.Free;
  end;
end;

function TFileAssMenuWindowsBackend.Uninstall(const MenuID: utf8string): TFileAssResult;
var
  Reg: TRegistry;
  Keys: TStringList;
  Caption: utf8string;
begin
  Reg := TRegistry.Create(KEY_READ or KEY_WRITE);
  Keys := TStringList.Create;
  try
    try
      Reg.RootKey := HKEY_CURRENT_USER;
      OwnedKeys(Reg, MenuID, Keys);
      if Keys.Count = 0 then Exit(FileAssResult(farSuccess, 'There was no menu entry to remove.'));
      if not ReadValue(Reg, ClassesKey + Keys[0], '', Caption) or (Caption = '') then Caption := MenuID;
      RemoveKeys(Reg, Keys);
      SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nil, nil);
      Result := FileAssResult(farSuccess, '"' + Caption + '" is removed from the Explorer menu.');
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    Keys.Free;
    Reg.Free;
  end;
end;

function TFileAssMenuWindowsBackend.GetStatus(Menu: TFileAssMenuManager; out Diagnostic: TFileAssResult): TFileAssStatus;
var
  Reg: TRegistry;
  Entries: TFileAssResources;
  Old: TStringList;
  I, Correct, Stale: integer;
  Key, Name, Value: utf8string;
begin
  Result := fasVerificationFailed;
  Reg := TRegistry.Create(KEY_READ);
  Entries := TFileAssResources.Create;
  Old := TStringList.Create;
  try
    try
      Reg.RootKey := HKEY_CURRENT_USER;
      BuildEntries(Menu, Entries);
      Correct := 0;
      for I := 0 to Entries.Count - 1 do
      begin
        SplitEntry(Entries[I].Path, Key, Name);
        if ReadValue(Reg, Key, Name, Value) and (Value = Entries[I].Contents) then Inc(Correct);
      end;
      OwnedKeys(Reg, Menu.InstalledID, Old);
      Stale := 0;
      for I := 0 to Old.Count - 1 do
        if Entries.IndexOfPath(ClassesKey + Old[I] + #9 + OwnerMark) < 0 then Inc(Stale);
      if (Correct = 0) and (Stale = 0) then Result := fasNotRegistered
      else if (Correct = Entries.Count) and (Stale = 0) then Result := fasFullyRegistered
      else
        Result := fasPartiallyRegistered;
      Diagnostic := FileAssResult(farSuccess, Format('%d of %d registry values are in place.', [Correct, Entries.Count]));
      if Stale > 0 then Diagnostic.Message := Diagnostic.Message + Format(' %d left from an earlier Install would be removed.', [Stale]);
    except
      on E: Exception do Diagnostic := FileAssFailure(E);
    end;
  finally
    Old.Free;
    Entries.Free;
    Reg.Free;
  end;
end;

function TFileAssMenuWindowsBackend.Preview(Menu: TFileAssMenuManager; Text: TStrings): TFileAssResult;
var
  Entries: TFileAssResources;
  I: integer;
  Key, Name: utf8string;
begin
  Entries := TFileAssResources.Create;
  try
    try
      BuildEntries(Menu, Entries);
      for I := 0 to Entries.Count - 1 do
      begin
        SplitEntry(Entries[I].Path, Key, Name);
        if Name = '' then Name := '(Default)';
        Text.Add('HKEY_CURRENT_USER\' + Key + '  ' + Name + ' = ' + Entries[I].Contents);
      end;
      Result := FileAssResult(farSuccess, 'This is what would be written to the registry.');
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    Entries.Free;
  end;
end;

function TFileAssMenuWindowsBackend.List(out Items: TFileAssMenuInfos): TFileAssResult;
var
  Reg: TRegistry;
  Names, Verbs, IDs: TStringList;
  Shells: TStringArray;
  Shell, Mark, Caption: utf8string;
  I, J: integer;
begin
  Items := nil;
  Reg := TRegistry.Create(KEY_READ);
  Names := TStringList.Create;
  Verbs := TStringList.Create;
  IDs := TStringList.Create;
  try
    try
      Reg.RootKey := HKEY_CURRENT_USER;
      Shells := nil;
      for I := Low(Parents) to High(Parents) do Shells := Concat(Shells, [ExcludeTrailingPathDelimiter(Parents[I])]);
      if Reg.OpenKeyReadOnly(UTF8Decode(ClassesKey + ExtensionsKey)) then
      begin
        Reg.GetKeyNames(Names);
        Reg.CloseKey;
      end;
      for I := 0 to Names.Count - 1 do Shells := Concat(Shells, [ExtensionsKey + '\' + utf8string(Names[I]) + '\shell']);
      for Shell in Shells do
      begin
        Verbs.Clear;
        if not Reg.OpenKeyReadOnly(UTF8Decode(ClassesKey + Shell)) then Continue;
        Reg.GetKeyNames(Verbs);
        Reg.CloseKey;
        for J := 0 to Verbs.Count - 1 do
        begin
          if not ReadValue(Reg, ClassesKey + Shell + '\' + utf8string(Verbs[J]), OwnerMark, Mark) or (Mark <> utf8string(Verbs[J])) then Continue;
          if IDs.IndexOf(Mark) >= 0 then Continue;
          IDs.Add(Mark);
          ReadValue(Reg, ClassesKey + Shell + '\' + Mark, '', Caption);
          SetLength(Items, Length(Items) + 1);
          Items[High(Items)].MenuID := Mark;
          Items[High(Items)].Caption := Caption;
          Items[High(Items)].InstalledIn := 'Explorer';
        end;
      end;
      Result := FileAssResult(farSuccess, Format('%d menu entries were found.', [Length(Items)]));
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    IDs.Free;
    Verbs.Free;
    Names.Free;
    Reg.Free;
  end;
end;

end.
