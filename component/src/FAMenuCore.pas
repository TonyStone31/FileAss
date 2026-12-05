unit FAMenuCore;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses Classes, SysUtils, FATypes;

type
  { Where in the file manager the entry shows: on a selected folder, on the
    empty space inside the folder being shown, or on selected files. }
  TFileAssMenuPlace = (fmpFolder, fmpInsideFolder, fmpFile);
  TFileAssMenuPlaces = set of TFileAssMenuPlace;

  { An entry found on the system by FileAssMenuList. }
  TFileAssMenuInfo = record
    MenuID: utf8string;
    Caption: utf8string;
    // the file managers that have it, such as "Nemo and Dolphin"
    InstalledIn: utf8string;
  end;
  TFileAssMenuInfos = array of TFileAssMenuInfo;

  TFileAssMenuManager = class;

  { What one operating system does with an entry.  FAMenuLinux and
    FAMenuWindows each have one. }
  TFileAssMenuBackend = class
  public
    function Install(Menu: TFileAssMenuManager): TFileAssResult; virtual; abstract;
    function Uninstall(const MenuID: utf8string): TFileAssResult; virtual; abstract;
    function GetStatus(Menu: TFileAssMenuManager; out Diagnostic: TFileAssResult): TFileAssStatus; virtual; abstract;
    function Preview(Menu: TFileAssMenuManager; Text: TStrings): TFileAssResult; virtual; abstract;
    function List(out Items: TFileAssMenuInfos): TFileAssResult; virtual; abstract;
  end;

  { One entry in the file manager's right-click menu that starts a program.
    TFileAssMenu is this class on the component palette; a program with no
    forms can create it directly.  Setting the properties changes nothing on
    the system: Install does, and Uninstall takes it out again. }
  TFileAssMenuManager = class(TComponent)
  private
    Identifier, MenuCaption, MenuHint, ProgramPath, ProgramArguments: utf8string;
    Extensions, LinuxIconName, WindowsIconName: utf8string;
    Places: TFileAssMenuPlaces;
    ErrorHandler: TFileAssErrorEvent;
    function Report(const Value: TFileAssResult): TFileAssResult;
    function CheckSettings: TFileAssResult;
    function Ready(out Why: TFileAssResult; NeedProgram: boolean): boolean;
  public
    constructor Create(AOwner: TComponent); override;
    { ExecutablePath, or this program when that is blank (in the form
      designer, a stand-in path). }
    function Executable: utf8string;
    { MenuID, or one made from the program's name and the Caption. }
    function InstalledID: utf8string;
    { FileExtensions as a list, each lowercase with its dot. }
    function ExtensionList: TStringArray;
    { Checks the settings without touching the system. }
    function Validate: TFileAssResult;
    { Puts the entry in every file manager found.  Run it again after a
      change and the old entry is replaced. }
    function Install: TFileAssResult;
    { Takes the entry out of every file manager. }
    function Uninstall: TFileAssResult;
    function IsInstalled: boolean;
    function GetStatus: TFileAssStatus; overload;
    function GetStatus(out Diagnostic: TFileAssResult): TFileAssStatus; overload;
    { The files or registry values Install would write. }
    function Preview(Text: TStrings): TFileAssResult;
  published
    // The text in the menu, such as Open MyApp Here. Required.
    property Caption: utf8string read MenuCaption write MenuCaption;
    // Where the entry shows: on a folder, inside a folder (the empty space),
    // on files. The program gets the folder or the files as its parameters.
    property ShowOn: TFileAssMenuPlaces read Places write Places default [fmpFolder, fmpInsideFolder];
    // With fmpFile, only files with these extensions, such as .md;.txt.
    // Blank means every file.
    property FileExtensions: utf8string read Extensions write Extensions;
    // The program to start. Blank means this program.
    property ExecutablePath: utf8string read ProgramPath write ProgramPath;
    // Put before the folder or file names, such as --new-window. Quote an
    // argument with spaces in double quotes.
    property Arguments: utf8string read ProgramArguments write ProgramArguments;
    // A short line some file managers show as a tooltip. Optional.
    property Hint: utf8string read MenuHint write MenuHint;
    // Linux: an icon name from the theme, or an SVG or 128-pixel PNG file.
    // A relative path is beside the executable. Blank shows no icon.
    property LinuxIcon: utf8string read LinuxIconName write LinuxIconName;
    // Windows: an .ico file, or a resource such as C:\App\app.exe,0. Blank
    // uses the program's own icon.
    property WindowsIcon: utf8string read WindowsIconName write WindowsIconName;
    // Names what is installed, so Uninstall finds it again. Blank makes one
    // from the program's name and the Caption; set your own, such as
    // org.example.myapp.openhere, if the Caption may change later.
    property MenuID: utf8string read Identifier write Identifier;
    // Called when an operation fails. The methods return the same result,
    // and no dialog is shown either way.
    property OnError: TFileAssErrorEvent read ErrorHandler write ErrorHandler;
  end;

{ The ID a blank MenuID stands for. }
function FileAssMenuDefaultID(const Caption, ExecutablePath: utf8string): utf8string;
{ Every entry FileAss has installed for this user, by any program. }
function FileAssMenuList(out Items: TFileAssMenuInfos): TFileAssResult;
{ Takes out an entry by its ID, whatever program put it there. }
function FileAssMenuRemove(const MenuID: utf8string): TFileAssResult;

{ One line each, no component needed: a menu entry that starts this program
  (or ExecutablePath) on a folder and inside one. }
function InstallFileMenu(const Caption: utf8string; ShowOn: TFileAssMenuPlaces = [fmpFolder, fmpInsideFolder];
  const ExecutablePath: utf8string = ''; const Arguments: utf8string = ''): TFileAssResult;
function RemoveFileMenu(const Caption: utf8string; const ExecutablePath: utf8string = ''): TFileAssResult;

implementation

uses
  FAFormats, FAValidation
  {$if defined(windows)}, FAMenuWindows{$elseif defined(linux)}, FAMenuLinux{$endif};

const
  NoBackend = 'File manager menus are not available on this platform.';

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

function NewBackend: TFileAssMenuBackend;
begin
  {$if defined(windows)}
  Result := TFileAssMenuWindowsBackend.Create;
  {$elseif defined(linux)}
  Result := TFileAssMenuLinuxBackend.Create;
  {$else}
  Result := nil;
  {$endif}
end;

{ lowercase letters, digits and dashes, starting with a letter }
function Slug(const Value: utf8string): utf8string;
var
  I: integer;
  C: char;
begin
  Result := '';
  for I := 1 to Length(Value) do
  begin
    C := LowerCase(Value[I]);
    if C in ['a'..'z', '0'..'9'] then Result := Result + C
    else if (Result <> '') and (Result[Length(Result)] <> '-') then Result := Result + '-';
  end;
  while (Result <> '') and (Result[Length(Result)] = '-') do Delete(Result, Length(Result), 1);
  if Result = '' then Result := 'menu'
  else if not (Result[1] in ['a'..'z']) then Result := 'm' + Result;
end;

function FileAssMenuDefaultID(const Caption, ExecutablePath: utf8string): utf8string;
begin
  Result := 'local.' + Slug(ChangeFileExt(ExtractFileName(ExecutablePath), '')) + '.' + Slug(Caption);
end;

constructor TFileAssMenuManager.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Places := [fmpFolder, fmpInsideFolder];
end;

function TFileAssMenuManager.Report(const Value: TFileAssResult): TFileAssResult;
begin
  Result := Value;
  if not Result.Succeeded and Assigned(ErrorHandler) then ErrorHandler(Self, Result);
end;

function TFileAssMenuManager.Executable: utf8string;
begin
  Result := ProgramPath;
  if Result <> '' then Exit;
  // the designer is not the program, so its preview shows a stand-in
  if csDesigning in ComponentState then
    Result := {$ifdef windows}'C:\Program Files\YourProgram\yourprogram.exe'{$else}'/usr/bin/yourprogram'{$endif}
  else
    Result := FileAssExecutable;
end;

function TFileAssMenuManager.InstalledID: utf8string;
begin
  Result := Identifier;
  if Result = '' then Result := FileAssMenuDefaultID(MenuCaption, Executable);
end;

function TFileAssMenuManager.ExtensionList: TStringArray;
var
  Part: utf8string;
begin
  Result := nil;
  for Part in SplitText(Extensions, [';', ',', ' ']) do
    if Trim(Part) <> '' then
    begin
      if Trim(Part)[1] = '.' then Result := Concat(Result, [LowerCase(Trim(Part))])
      else
        Result := Concat(Result, ['.' + LowerCase(Trim(Part))]);
    end;
end;

function TFileAssMenuManager.Validate: TFileAssResult;
begin
  Result := Report(CheckSettings);
end;

function TFileAssMenuManager.CheckSettings: TFileAssResult;
var
  Path, Extension: utf8string;
  Parsed: TStringList;
  I: integer;
begin
  Result := FileAssResult(farInvalidConfiguration, 'A Caption is required.');
  if Trim(MenuCaption) = '' then Exit;
  Result.Message := 'The Caption, Hint, Arguments and icons must not contain control characters.';
  if FileAssContainsControl(MenuCaption) or FileAssContainsControl(MenuHint) or FileAssContainsControl(ProgramArguments) or
    FileAssContainsControl(LinuxIconName) or FileAssContainsControl(WindowsIconName) or FileAssContainsControl(Extensions) then
    Exit;
  Result.Message := 'MenuID must look like org.example.myapp.openhere: letters, digits and dashes, in parts joined by dots.';
  if not FileAssValidIdentifier(InstalledID) then Exit;
  Result.Message := 'ShowOn needs at least one place.';
  if Places = [] then Exit;
  for Extension in ExtensionList do
  begin
    Result.Message := 'Not a file extension: ' + Extension;
    if Length(Extension) < 2 then Exit;
    for I := 2 to Length(Extension) do
      if not (Extension[I] in ['a'..'z', '0'..'9', '_', '-']) then Exit;
  end;
  Parsed := TStringList.Create;
  try
    Result.Message := 'Arguments has an unmatched double quote.';
    if not FileAssParseArguments(ProgramArguments, Parsed) then Exit;
  finally
    Parsed.Free;
  end;
  Path := Executable;
  Result.Message := 'ExecutablePath must be a full path, such as ' + {$ifdef windows}'C:\Programs\MyApp\myapp.exe'{$else}'/usr/bin/myapp'{$endif} + '.';
  if (Path = '') or FileAssContainsControl(Path) then Exit;
  {$ifdef windows}
  if not (((Length(Path) >= 3) and (Path[2] = ':') and (Path[3] in ['\', '/'])) or (Copy(Path, 1, 2) = '\\')) or (Pos('"', Path) > 0) then
    Exit;
  {$else}
  if Path[1] <> '/' then Exit;
  {$endif}
  Result := FileAssResult(farSuccess, 'The menu entry is ready to install.');
end;

{ The designer must never install anything, and some platforms have
  nothing to install into. }
function TFileAssMenuManager.Ready(out Why: TFileAssResult; NeedProgram: boolean): boolean;
begin
  if csDesigning in ComponentState then
    Why := FileAssResult(farUnsupported, 'Nothing is changed on the system at design time.')
  else
  begin
    Why := CheckSettings;
    {$ifdef windows}
    if Why.Succeeded and NeedProgram and not FileExists(UTF8Decode(Executable)) then
    {$else}
    if Why.Succeeded and NeedProgram and not FileExists(Executable) then
    {$endif}
      Why := FileAssResult(farNotFound, 'The program does not exist: ' + Executable);
  end;
  Result := Why.Succeeded;
end;

function TFileAssMenuManager.Install: TFileAssResult;
var
  Backend: TFileAssMenuBackend;
begin
  if Ready(Result, True) then
  begin
    Backend := NewBackend;
    try
      if Backend = nil then Result := FileAssResult(farUnsupported, NoBackend)
      else
        Result := Backend.Install(Self);
    finally
      Backend.Free;
    end;
  end;
  Result := Report(Result);
end;

function TFileAssMenuManager.Uninstall: TFileAssResult;
begin
  // only the ID is needed: removal goes by name, whatever the settings are now
  if csDesigning in ComponentState then
    Result := FileAssResult(farUnsupported, 'Nothing is changed on the system at design time.')
  else
    Result := FileAssMenuRemove(InstalledID);
  Result := Report(Result);
end;

function TFileAssMenuManager.GetStatus(out Diagnostic: TFileAssResult): TFileAssStatus;
var
  Backend: TFileAssMenuBackend;
begin
  Result := fasVerificationFailed;
  Diagnostic := CheckSettings;
  if Diagnostic.Succeeded then
  begin
    Backend := NewBackend;
    try
      if Backend = nil then
      begin
        Diagnostic := FileAssResult(farUnsupported, NoBackend);
        Result := fasUnavailable;
      end
      else
        Result := Backend.GetStatus(Self, Diagnostic);
    finally
      Backend.Free;
    end;
  end;
  Diagnostic := Report(Diagnostic);
end;

function TFileAssMenuManager.GetStatus: TFileAssStatus;
var
  Diagnostic: TFileAssResult;
begin
  Result := GetStatus(Diagnostic);
end;

function TFileAssMenuManager.IsInstalled: boolean;
begin
  Result := GetStatus = fasFullyRegistered;
end;

function TFileAssMenuManager.Preview(Text: TStrings): TFileAssResult;
var
  Backend: TFileAssMenuBackend;
begin
  Text.Clear;
  Result := CheckSettings;
  if Result.Succeeded then
  begin
    Backend := NewBackend;
    try
      if Backend = nil then Result := FileAssResult(farUnsupported, NoBackend)
      else
        Result := Backend.Preview(Self, Text);
    finally
      Backend.Free;
    end;
  end;
  Result := Report(Result);
end;

function FileAssMenuList(out Items: TFileAssMenuInfos): TFileAssResult;
var
  Backend: TFileAssMenuBackend;
begin
  Items := nil;
  Backend := NewBackend;
  try
    if Backend = nil then Result := FileAssResult(farUnsupported, NoBackend)
    else
      Result := Backend.List(Items);
  finally
    Backend.Free;
  end;
end;

function FileAssMenuRemove(const MenuID: utf8string): TFileAssResult;
var
  Backend: TFileAssMenuBackend;
begin
  if not FileAssValidIdentifier(MenuID) then Exit(FileAssResult(farInvalidConfiguration, 'Not a menu ID: ' + MenuID));
  Backend := NewBackend;
  try
    if Backend = nil then Result := FileAssResult(farUnsupported, NoBackend)
    else
      Result := Backend.Uninstall(MenuID);
  finally
    Backend.Free;
  end;
end;

function InstallFileMenu(const Caption: utf8string; ShowOn: TFileAssMenuPlaces; const ExecutablePath, Arguments: utf8string): TFileAssResult;
var
  Menu: TFileAssMenuManager;
begin
  Menu := TFileAssMenuManager.Create(nil);
  try
    Menu.Caption := Caption;
    Menu.ShowOn := ShowOn;
    Menu.ExecutablePath := ExecutablePath;
    Menu.Arguments := Arguments;
    Result := Menu.Install;
  finally
    Menu.Free;
  end;
end;

function RemoveFileMenu(const Caption: utf8string; const ExecutablePath: utf8string): TFileAssResult;
var
  Path: utf8string;
begin
  Path := ExecutablePath;
  if Path = '' then Path := FileAssExecutable;
  Result := FileAssMenuRemove(FileAssMenuDefaultID(Caption, Path));
end;

end.
