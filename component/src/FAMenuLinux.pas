unit FAMenuLinux;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses Classes, SysUtils, FATypes, FAFormats, FAMenuCore;

type
  TFileAssMenuHost = (fmhNemo, fmhCaja, fmhNautilus, fmhDolphin);
  TFileAssMenuHosts = set of TFileAssMenuHost;

  { Linux: Nemo and Caja actions, a Nautilus script and Dolphin service
    menus, under the user's data directory.  Each file carries a marker line
    with the MenuID, and only files with that line are ever replaced or
    deleted.  Thunar keeps its actions in one shared uca.xml, so it is left
    alone. }
  TFileAssMenuLinuxBackend = class(TFileAssMenuBackend)
  private
    procedure Build(Menu: TFileAssMenuManager; const Root: utf8string; Hosts: TFileAssMenuHosts;
      Resources: TFileAssResources; var Notes: utf8string);
  public
    function Install(Menu: TFileAssMenuManager): TFileAssResult; override;
    function Uninstall(const MenuID: utf8string): TFileAssResult; override;
    function GetStatus(Menu: TFileAssMenuManager; out Diagnostic: TFileAssResult): TFileAssStatus; override;
    function Preview(Menu: TFileAssMenuManager; Text: TStrings): TFileAssResult; override;
    function List(out Items: TFileAssMenuInfos): TFileAssResult; override;
  end;

const
  FileAssMenuHostNames: array[TFileAssMenuHost] of string = ('Nemo', 'Caja', 'Nautilus', 'Dolphin');
  FileAssMenuFolders: array[TFileAssMenuHost] of string = ('nemo/actions/', 'file-manager/actions/', 'nautilus/scripts/', 'kio/servicemenus/');

{ $XDG_DATA_HOME, else ~/.local/share }
function FileAssMenuDataHome: utf8string;
{ file managers whose program is on the PATH or whose data folder exists }
function FileAssMenuHostsFound(const Root: utf8string): TFileAssMenuHosts;
{ the MenuID a file is marked with, or '' }
function FileAssMenuFileID(const Path: utf8string): utf8string;

implementation

uses Process, BaseUnix, StrUtils;

const
  Marker = '# FileAss menu entry ';
  MarkerEnd = ' - uninstalling it deletes this file.';

{ Value cut at any of Separators, empty parts kept }
function SplitText(const Value: utf8string; const Separators: TSysCharSet): TStringArray;
var
  I, Start: integer;
begin
  Result := nil;
  Start := 1;
  for I := 1 to Length(Value) + 1 do
    if (I > Length(Value)) or (Value[I] in Separators) then
    begin
      Result := Concat(Result, [Copy(Value, Start, I - Start)]);
      Start := I + 1;
    end;
end;

function FileAssMenuDataHome: utf8string;
begin
  Result := GetEnvironmentVariable('XDG_DATA_HOME');
  if (Result = '') or (Result[1] <> '/') then
  begin
    Result := GetEnvironmentVariable('HOME');
    if (Result = '') or (Result[1] <> '/') then
      raise Exception.Create('Neither XDG_DATA_HOME nor HOME names a directory.');
    Result := IncludeTrailingPathDelimiter(Result) + '.local/share';
  end;
  Result := ExcludeTrailingPathDelimiter(Result);
end;

function FileAssMenuHostsFound(const Root: utf8string): TFileAssMenuHosts;
const
  Programs: array[TFileAssMenuHost] of string = ('nemo', 'caja', 'nautilus', 'dolphin');
  Folders: array[TFileAssMenuHost] of string = ('nemo', 'caja', 'nautilus', 'kio/servicemenus');
var
  Host: TFileAssMenuHost;
begin
  Result := [];
  for Host in TFileAssMenuHost do
    if (ExeSearch(Programs[Host], GetEnvironmentVariable('PATH')) <> '') or DirectoryExists(Root + '/' + Folders[Host]) then
      Include(Result, Host);
end;

function ReadSmall(const Path: utf8string): utf8string;
var
  Info: Stat;
begin
  Result := '';
  if (fpStat(Path, Info) <> 0) or not fpS_ISREG(Info.st_mode) or (Info.st_size > 65536) then Exit;
  try
    Result := FileAssReadFile(Path);
  except
    Result := '';
  end;
end;

function MarkedID(const Text: utf8string): utf8string;
var
  P, E: integer;
begin
  Result := '';
  P := Pos(#10 + Marker, Text);
  if P = 0 then Exit;
  Inc(P, Length(Marker) + 1);
  E := P;
  while (E <= Length(Text)) and not (Text[E] in [' ', #10]) do Inc(E);
  Result := Copy(Text, P, E - P);
end;

function FileAssMenuFileID(const Path: utf8string): utf8string;
begin
  Result := MarkedID(ReadSmall(Path));
end;

{ the first Name= of a key file, unescaped }
function NameIn(const Text: utf8string): utf8string;
var
  P, E: integer;
begin
  Result := '';
  P := Pos(#10 + 'Name=', Text);
  if P = 0 then Exit;
  Inc(P, 6);
  E := P;
  while (E <= Length(Text)) and (Text[E] <> #10) do Inc(E);
  Result := Copy(Text, P, E - P);
  Result := StringReplace(Result, '\s', ' ', [rfReplaceAll]);
  Result := StringReplace(Result, '\\', '\', [rfReplaceAll]);
end;

function HostOf(const RelativePath: utf8string; out Host: TFileAssMenuHost): boolean;
begin
  for Host in TFileAssMenuHost do
    if Pos(FileAssMenuFolders[Host], RelativePath) = 1 then Exit(True);
  Result := False;
end;

function HostList(Hosts: TFileAssMenuHosts): utf8string;
var
  Host: TFileAssMenuHost;
  Names: TStringArray;
  I: integer;
begin
  Names := nil;
  for Host in Hosts do Names := Concat(Names, [FileAssMenuHostNames[Host]]);
  Result := '';
  for I := 0 to High(Names) do
    if I = 0 then Result := Names[I]
    else if I = High(Names) then Result := Result + ' and ' + Names[I]
    else
      Result := Result + ', ' + Names[I];
end;

{ The files of this ID now installed, as paths below Root: marked menu
  files, and the icon named after the ID. }
procedure OwnedFiles(const Root, ID: utf8string; Found: TStrings);
var
  Host: TFileAssMenuHost;
  Info: TSearchRec;
  Icons: array[0..1] of utf8string;
  Icon: utf8string;
begin
  for Host in TFileAssMenuHost do
  begin
    if FindFirst(Root + '/' + FileAssMenuFolders[Host] + '*', faAnyFile and not faDirectory, Info) = 0 then
      repeat
        if FileAssMenuFileID(Root + '/' + FileAssMenuFolders[Host] + Info.Name) = ID then
          Found.Add(FileAssMenuFolders[Host] + Info.Name);
      until FindNext(Info) <> 0;
    FindClose(Info);
  end;
  Icons[0] := 'icons/hicolor/scalable/apps/' + ID + '-menu.svg';
  Icons[1] := 'icons/hicolor/128x128/apps/' + ID + '-menu.png';
  for Icon in Icons do
    if FileExists(Root + '/' + Icon) then Found.Add(Icon);
end;

{ A newer directory time is what makes running programs look again. }
procedure RefreshIcons(const Root: utf8string);
var
  Utility: string;
  Output: string;
begin
  if not DirectoryExists(Root + '/icons/hicolor') then Exit;
  Utility := ExeSearch('gtk-update-icon-cache', GetEnvironmentVariable('PATH'));
  if Utility <> '' then RunCommand(Utility, ['--ignore-theme-index', '--force', Root + '/icons/hicolor'], Output);
  fpUtime(PChar(Root + '/icons/hicolor'), nil);
end;

{ a value for a key file, with ; escaped for a list key }
function ListValue(const S: utf8string): utf8string;
begin
  Result := StringReplace(FileAssDesktopValue(S), ';', '\;', [rfReplaceAll]) + ';';
end;

{ single quotes for sh: a quote inside becomes '\'' }
function ShellQuote(const S: utf8string): utf8string;
begin
  Result := '''' + StringReplace(S, '''', '''\''''', [rfReplaceAll]) + '''';
end;

{ *.md as a case-insensitive sh pattern: *.[mM][dD] }
function ShellPattern(const Extension: utf8string): utf8string;
var
  C: char;
begin
  Result := '*';
  for C in Extension do
    if C in ['a'..'z'] then Result := Result + '[' + C + UpCase(C) + ']'
    else
      Result := Result + C;
end;

{ The MIME types shared-mime-info gives an extension, for Dolphin, which
  matches by type and not by name. }
function MimeTypesOf(const Root, Extension: utf8string): TStringArray;
var
  Dirs, Lines, Fields: TStringArray;
  Dir, Line, Pattern: utf8string;
  Text: utf8string;
begin
  Result := nil;
  Dirs := Concat([Root], SplitText(GetEnvironmentVariable('XDG_DATA_DIRS'), [':']));
  if GetEnvironmentVariable('XDG_DATA_DIRS') = '' then Dirs := [Root, '/usr/local/share', '/usr/share'];
  for Dir in Dirs do
  begin
    if (Dir = '') or not FileExists(Dir + '/mime/globs2') then Continue;
    try
      Text := FileAssReadFile(Dir + '/mime/globs2');
    except
      Continue;
    end;
    Lines := SplitText(Text, [#10]);
    for Line in Lines do
    begin
      if (Line = '') or (Line[1] = '#') then Continue;
      Fields := SplitText(Line, [':']);
      if Length(Fields) < 3 then Continue;
      Pattern := LowerCase(Fields[2]);
      if (Pattern = '*' + Extension) and (IndexStr(Fields[1], Result) < 0) then Result := Concat(Result, [Fields[1]]);
    end;
  end;
end;

procedure TFileAssMenuLinuxBackend.Build(Menu: TFileAssMenuManager; const Root: utf8string; Hosts: TFileAssMenuHosts;
  Resources: TFileAssResources; var Notes: utf8string);
var
  ID, Exec, Head, Icon, Path, Ext, NemoExtensions, CajaNames, ScriptExec, Mark, Mimes, Missing: utf8string;
  Parsed: TStringList;
  Extensions, Types: TStringArray;
  I: integer;

  function Line(const Key, Value: utf8string): utf8string;
  begin
    if Value = '' then Result := ''
    else
      Result := Key + '=' + FileAssDesktopValue(Value) + #10;
  end;

  procedure Nemo(const Kind, Selection, Exts, Token: utf8string);
  begin
    Resources.AddFile(FileAssMenuFolders[fmhNemo] + ID + '.' + Kind + '.nemo_action',
      '[Nemo Action]' + #10 + Mark + Line('Name', Menu.Caption) + Line('Comment', Menu.Hint) + 'Exec=' + Exec + ' ' + Token + #10 +
      Line('Icon-Name', Icon) + 'Selection=' + Selection + #10 + 'Extensions=' + Exts + #10 +
      // hides the item when the program is no longer there
      'Dependencies=' + ListValue(Menu.Executable) + #10);
  end;

  procedure Caja(const Kind, Context, Location, Mime, Names, Token: utf8string);
  begin
    Resources.AddFile(FileAssMenuFolders[fmhCaja] + ID + '.' + Kind + '.desktop',
      '[Desktop Entry]' + #10 + Mark + 'Type=Action' + #10 + Line('Name', Menu.Caption) + Line('Tooltip', Menu.Hint) + Line('Icon', Icon) +
      'TargetContext=' + Context + #10 + 'TargetLocation=' + Location + #10 + 'Profiles=main;' + #10 + #10 + '[X-Action-Profile main]' + #10 +
      Line('Name', Menu.Caption) + 'MimeTypes=' + Mime + #10 + Names + 'Schemes=file;' + #10 + 'Exec=' + Exec + ' ' + Token + #10);
  end;

  procedure Dolphin(const Kind, Mime: utf8string);
  begin
    Resources.AddFile(FileAssMenuFolders[fmhDolphin] + ID + '.' + Kind + '.desktop',
      '[Desktop Entry]' + #10 + Mark + 'Type=Service' + #10 + 'MimeType=' + Mime + #10 + 'Actions=open;' + #10 + 'X-KDE-Priority=TopLevel' + #10 +
      #10 + '[Desktop Action open]' + #10 + Line('Name', Menu.Caption) + Line('Icon', Icon) + 'Exec=' + Exec + ' %F' + #10);
  end;

begin
  ID := Menu.InstalledID;
  Mark := Marker + ID + MarkerEnd + #10;
  Extensions := Menu.ExtensionList;
  Parsed := TStringList.Create;
  try
    FileAssParseArguments(Menu.Arguments, Parsed);
    Exec := FileAssDesktopArgument(Menu.Executable);
    ScriptExec := ShellQuote(Menu.Executable);
    for I := 0 to Parsed.Count - 1 do
    begin
      Exec := Exec + ' ' + FileAssDesktopArgument(Parsed[I]);
      ScriptExec := ScriptExec + ' ' + ShellQuote(Parsed[I]);
    end;
  finally
    Parsed.Free;
  end;

  // an icon given as a file is installed into the hicolor theme
  Icon := Menu.LinuxIcon;
  if Pos('/', Icon) > 0 then
  begin
    Path := Icon;
    if Path[1] <> '/' then Path := ExpandFileName(IncludeTrailingPathDelimiter(ExtractFileDir(Menu.Executable)) + Path);
    Ext := LowerCase(ExtractFileExt(Path));
    if Ext = '.svg' then Resources.AddFile('icons/hicolor/scalable/apps/' + ID + '-menu.svg', FileAssReadFile(Path))
    else if Ext = '.png' then Resources.AddFile('icons/hicolor/128x128/apps/' + ID + '-menu.png', FileAssReadFile(Path))
    else
      raise EFileAssConfiguration.Create('A Linux icon file must be an SVG or a 128-pixel PNG: ' + Menu.LinuxIcon);
    Icon := ID + '-menu';
  end;

  NemoExtensions := '';
  CajaNames := '';
  for Ext in Extensions do
  begin
    NemoExtensions := NemoExtensions + Copy(Ext, 2, MaxInt) + ';';
    CajaNames := CajaNames + '*' + Ext + ';';
  end;
  if NemoExtensions = '' then NemoExtensions := 'nodirs;';
  if CajaNames <> '' then CajaNames := 'Basenames=' + CajaNames + #10;

  if fmhNemo in Hosts then
  begin
    if fmpFolder in Menu.ShowOn then Nemo('folder', 'notnone', 'dir;', '%F');
    if fmpInsideFolder in Menu.ShowOn then Nemo('here', 'none', 'any;', '%P');
    if fmpFile in Menu.ShowOn then Nemo('file', 'notnone', NemoExtensions, '%F');
  end;
  if fmhCaja in Hosts then
  begin
    // TargetLocation is the empty space of a folder, and there %f is that folder
    if fmpFolder in Menu.ShowOn then Caja('folder', 'true', 'false', 'inode/directory;', '', '%F');
    if fmpInsideFolder in Menu.ShowOn then Caja('here', 'false', 'true', 'inode/directory;', '', '%f');
    if fmpFile in Menu.ShowOn then Caja('file', 'true', 'false', 'all/allfiles;', CajaNames, '%F');
  end;
  if fmhNautilus in Hosts then
  begin
    { Nautilus lists every script under Scripts, on a selection and on the
      empty space, so the script picks what it was given itself. }
    Head := '';
    for Ext in Extensions do
    begin
      if Head <> '' then Head := Head + '|';
      Head := Head + ShellPattern(Ext);
    end;
    if Head = '' then Head := '*';
    Resources.AddFile(FileAssMenuFolders[fmhNautilus] + StringReplace(Menu.Caption, '/', '-', [rfReplaceAll]),
      '#!/bin/sh' + #10 + Mark + 'set -f' + #10 + 'IFS=''' + #10 + '''' + #10 + 'set --' + #10 +
      'for p in $NAUTILUS_SCRIPT_SELECTED_FILE_PATHS; do' + #10 + '  if [ -d "$p" ]; then' + #10 +
      BoolToStr(fmpFolder in Menu.ShowOn, '    set -- "$@" "$p"', '    :') + #10 + '  else' + #10 +
      BoolToStr(fmpFile in Menu.ShowOn, '    case "$p" in ' + Head + ') set -- "$@" "$p";; esac', '    :') + #10 + '  fi' + #10 + 'done' + #10 +
      'unset IFS' + #10 + 'if [ $# -eq 0 ]; then' + #10 +
      BoolToStr(fmpInsideFolder in Menu.ShowOn, '  set -- "$PWD"', '  exit 0') + #10 + 'fi' + #10 + 'exec ' + ScriptExec + ' "$@"' + #10);
  end;
  if fmhDolphin in Hosts then
  begin
    // Dolphin shows a folder's entry both on the folder and on its empty space
    if Menu.ShowOn * [fmpFolder, fmpInsideFolder] <> [] then Dolphin('folder', 'inode/directory;');
    if fmpFile in Menu.ShowOn then
    begin
      Mimes := '';
      Missing := '';
      for Ext in Extensions do
      begin
        Types := MimeTypesOf(Root, Ext);
        if Types = nil then Missing := Missing + ' ' + Ext;
        for I := 0 to High(Types) do
          if Pos(Types[I] + ';', Mimes) = 0 then Mimes := Mimes + Types[I] + ';';
      end;
      if Extensions = nil then Mimes := 'all/allfiles;';
      if Mimes <> '' then Dolphin('file', Mimes);
      if Missing <> '' then
        Notes := Notes + 'Dolphin matches files by type, and no type is known for' + Missing + '. ';
    end;
  end;
end;

function TFileAssMenuLinuxBackend.Install(Menu: TFileAssMenuManager): TFileAssResult;
var
  Resources: TFileAssResources;
  Old: TStringList;
  Root, ID, Notes, Again, Path, Other: utf8string;
  Hosts, Done, Refused: TFileAssMenuHosts;
  Host: TFileAssMenuHost;
  I: integer;
  Icons: boolean;
begin
  Resources := TFileAssResources.Create;
  Old := TStringList.Create;
  try
    try
      Root := FileAssMenuDataHome;
      ID := Menu.InstalledID;
      Hosts := FileAssMenuHostsFound(Root);
      if Hosts = [] then
        Exit(FileAssResult(farUnsupported, 'No file manager was found that FileAss can add a menu entry to. It knows Nemo, Caja, Nautilus and Dolphin.'));
      Notes := '';
      // a file of the same name that something else made stays, and that file manager is skipped
      Refused := [];
      Build(Menu, Root, Hosts, Resources, Notes);
      for I := 0 to Resources.Count - 1 do
      begin
        Path := Root + '/' + Resources[I].Path;
        if HostOf(Resources[I].Path, Host) and FileExists(Path) then
        begin
          Other := FileAssMenuFileID(Path);
          if Other <> ID then
          begin
            Include(Refused, Host);
            Notes := Notes + FileAssMenuHostNames[Host] + ' already has ' + Resources[I].Path + ', and it is not this entry''s. ';
          end;
        end;
      end;
      if Refused <> [] then
      begin
        Resources.Clear;
        Again := '';
        Build(Menu, Root, Hosts - Refused, Resources, Again);
      end;
      // whatever an earlier Install wrote that this one does not
      OwnedFiles(Root, ID, Old);
      Icons := False;
      for I := 0 to Old.Count - 1 do
        if Resources.IndexOfPath(Old[I]) < 0 then
        begin
          if not DeleteFile(Root + '/' + Old[I]) then raise Exception.Create('Cannot remove ' + Old[I]);
          Icons := Icons or (Pos('icons/', Old[I]) = 1);
        end;
      Done := [];
      for I := 0 to Resources.Count - 1 do
      begin
        Path := Root + '/' + Resources[I].Path;
        if not ForceDirectories(ExtractFileDir(Path)) then raise Exception.Create('Cannot create ' + ExtractFileDir(Path));
        FileAssWriteFile(Path, Resources[I].Contents);
        if HostOf(Resources[I].Path, Host) then
        begin
          Include(Done, Host);
          // a Nautilus script runs only with it, Dolphin reads a menu only with it
          if Host in [fmhNautilus, fmhDolphin] then FpChmod(Path, &755);
        end
        else
          Icons := True;
      end;
      if Icons then RefreshIcons(Root);
      if Done = [] then Result := FileAssResult(farOperationFailed, '"' + Menu.Caption + '" was not added. ' + Trim(Notes))
      else
      begin
        Result := FileAssResult(farSuccess, '"' + Menu.Caption + '" is added to ' + HostList(Done) + '.');
        if Notes <> '' then
        begin
          Result.Code := farPartialSuccess;
          Result.Message := Result.Message + ' ' + Trim(Notes);
        end;
      end;
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    Old.Free;
    Resources.Free;
  end;
end;

function TFileAssMenuLinuxBackend.Uninstall(const MenuID: utf8string): TFileAssResult;
var
  Found: TStringList;
  Root, Caption, Name: utf8string;
  Removed: TFileAssMenuHosts;
  Host: TFileAssMenuHost;
  I: integer;
  Icons: boolean;
begin
  Found := TStringList.Create;
  try
    try
      Root := FileAssMenuDataHome;
      OwnedFiles(Root, MenuID, Found);
      if Found.Count = 0 then Exit(FileAssResult(farSuccess, 'There was no menu entry to remove.'));
      Caption := '';
      Removed := [];
      Icons := False;
      for I := 0 to Found.Count - 1 do
      begin
        if Caption = '' then
        begin
          Name := NameIn(ReadSmall(Root + '/' + Found[I]));
          if Name <> '' then Caption := Name;
        end;
        if not DeleteFile(Root + '/' + Found[I]) then raise Exception.Create('Cannot remove ' + Found[I]);
        if HostOf(Found[I], Host) then Include(Removed, Host)
        else
          Icons := True;
      end;
      if Icons then RefreshIcons(Root);
      if Caption = '' then Caption := MenuID;
      if Removed = [] then Result := FileAssResult(farSuccess, 'The menu entry''s icon is removed.')
      else
        Result := FileAssResult(farSuccess, '"' + Caption + '" is removed from ' + HostList(Removed) + '.');
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    Found.Free;
  end;
end;

function TFileAssMenuLinuxBackend.GetStatus(Menu: TFileAssMenuManager; out Diagnostic: TFileAssResult): TFileAssStatus;
var
  Resources: TFileAssResources;
  Old: TStringList;
  Root, Notes: utf8string;
  I, Correct, Stale: integer;
begin
  Result := fasVerificationFailed;
  Resources := TFileAssResources.Create;
  Old := TStringList.Create;
  try
    try
      Root := FileAssMenuDataHome;
      Notes := '';
      Build(Menu, Root, FileAssMenuHostsFound(Root), Resources, Notes);
      Correct := 0;
      for I := 0 to Resources.Count - 1 do
        if FileExists(Root + '/' + Resources[I].Path) and (FileAssReadFile(Root + '/' + Resources[I].Path) = Resources[I].Contents) then
          Inc(Correct);
      OwnedFiles(Root, Menu.InstalledID, Old);
      Stale := 0;
      for I := 0 to Old.Count - 1 do
        if Resources.IndexOfPath(Old[I]) < 0 then Inc(Stale);
      if (Correct = 0) and (Stale = 0) then Result := fasNotRegistered
      else if (Correct = Resources.Count) and (Stale = 0) then Result := fasFullyRegistered
      else
        Result := fasPartiallyRegistered;
      Diagnostic := FileAssResult(farSuccess, Format('%d of %d files are installed and current.', [Correct, Resources.Count]));
      if Stale > 0 then Diagnostic.Message := Diagnostic.Message + Format(' %d left from an earlier Install would be removed.', [Stale]);
    except
      on E: Exception do Diagnostic := FileAssFailure(E);
    end;
  finally
    Old.Free;
    Resources.Free;
  end;
end;

function TFileAssMenuLinuxBackend.Preview(Menu: TFileAssMenuManager; Text: TStrings): TFileAssResult;
var
  Resources: TFileAssResources;
  Root, Notes: utf8string;
  Hosts: TFileAssMenuHosts;
  I: integer;
begin
  Resources := TFileAssResources.Create;
  try
    try
      Root := FileAssMenuDataHome;
      Hosts := FileAssMenuHostsFound(Root);
      Notes := '';
      // with no file manager found, show what each would get
      if Hosts = [] then Hosts := [Low(TFileAssMenuHost)..High(TFileAssMenuHost)];
      Build(Menu, Root, Hosts, Resources, Notes);
      for I := 0 to Resources.Count - 1 do
      begin
        Text.Add('[' + Resources[I].Path + ']');
        if Pos('icons/', Resources[I].Path) = 1 then Text.Add('(an icon file)')
        else
          Text.Add(Resources[I].Contents);
        Text.Add('');
      end;
      if Notes <> '' then Text.Add(Trim(Notes));
      Result := FileAssResult(farSuccess, 'This is what would be installed for ' + HostList(Hosts) + '.');
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    Resources.Free;
  end;
end;

function TFileAssMenuLinuxBackend.List(out Items: TFileAssMenuInfos): TFileAssResult;
var
  Root, Path, Text, ID, Name: utf8string;
  Host: TFileAssMenuHost;
  Info: TSearchRec;
  IDs: TStringList;
  Hosts: array of TFileAssMenuHosts;
  I: integer;
begin
  Items := nil;
  Hosts := nil;
  IDs := TStringList.Create;
  try
    try
      Root := FileAssMenuDataHome;
      for Host in TFileAssMenuHost do
      begin
        if FindFirst(Root + '/' + FileAssMenuFolders[Host] + '*', faAnyFile and not faDirectory, Info) = 0 then
          repeat
            Path := Root + '/' + FileAssMenuFolders[Host] + Info.Name;
            Text := ReadSmall(Path);
            ID := MarkedID(Text);
            if ID = '' then Continue;
            Name := NameIn(Text);
            if Name = '' then Name := Info.Name;
            I := IDs.IndexOf(ID);
            if I < 0 then
            begin
              I := IDs.Add(ID);
              SetLength(Items, I + 1);
              SetLength(Hosts, I + 1);
              Items[I].MenuID := ID;
              Items[I].Caption := Name;
              Hosts[I] := [];
            end;
            Include(Hosts[I], Host);
          until FindNext(Info) <> 0;
        FindClose(Info);
      end;
      for I := 0 to High(Items) do Items[I].InstalledIn := HostList(Hosts[I]);
      Result := FileAssResult(farSuccess, Format('%d menu entries were found.', [Length(Items)]));
    except
      on E: Exception do Result := FileAssFailure(E);
    end;
  finally
    IDs.Free;
  end;
end;

end.
