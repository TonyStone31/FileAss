# FileAss developer guide

[Back to the overview](README.md)

- [Install in Lazarus](#install-in-lazarus)
- [Object Inspector configuration](#configure-in-the-object-inspector)
- [Register and remove](#register-and-remove)
- [Export files for an installer](#export-association-files-for-an-installer)
- [Application launchers and icons](#application-launchers-and-icons)
- [Single-instance applications](#single-instance-applications)
- [File manager menu entries](#file-manager-menu-entries)
- [Console applications](#console-applications)

## Install in Lazarus

1. **Package → Open Package File (.lpk)** → open
   `component/fileass_runtime.lpk` → **Compile**.
2. Open `component/fileass_design.lpk` → **Use → Install**.
3. Allow Lazarus to rebuild and restart. Find `TFileAssMan`, `TFileAssInstance` and `TFileAssMenu` on the **FileAss** palette.

When updating the component source, rebuild and restart Lazarus too: its
installed components must match the properties saved in your forms.

The design package installs the palette entries and component editor, including
its runtime dependency automatically. Applications use only the runtime
package. Keep the directory structure intact.

## Configure in the Object Inspector

Drop `TFileAssMan` onto a form. Set `ApplicationID` and `ApplicationName`,
then open **FileTypes** and add an item for each extension. For Linux, each
item also needs a `MimeType`.

Property and event descriptions are included in the source. In Lazarus,
right-click the Object Inspector and enable **Show hints** and **Show information
box** (also available in its options). Hover over a property name for help,
or select it to read the explanation below the property list. The same help
is available for items in the **FileTypes** collection.

<details>
<summary><strong>Component properties</strong></summary>

| Property | Setting |
|---|---|
| `ApplicationID` | Required stable ID, e.g. `org.example.notepad`. Use your own ID and keep it unchanged between releases. |
| `ApplicationName` | Required display name, e.g. `My Notepad`. |
| `ApplicationDescription` | Optional short application description. |
| `ExecutablePath` | Blank uses the running executable. Design-time preview and installer generation require the deployed executable's absolute path. |
| `RegistrationScope` | Default: `fasCurrentUser`. `fasAllUsers` requires elevation on Windows or system-package deployment on Linux. |
| `SupportsMultipleFiles` | Default `False`. Set `True` for Linux batch arguments (`%F`) and Windows multi-selection (`MultiSelectModel` `Player`, with shell limits). |
| `ShowInApplicationMenu` | Default `False`. Show the Linux launcher in the Applications menu when registering or exporting. |
| `ClaimDefault` | Default `False`. On Linux, make the program the default for its types in the user's `mimeapps.list` when registering, and report another program there as needing repair. Off leaves the default to the user. |
| `LinuxApplicationIcon` | Launcher icon: SVG/128-pixel PNG path or installed theme name. Relative paths resolve beside the executable. |
| `MacApplicationIcon` | Application icon filename, such as `App.icns`, supplied by the installer in the bundle's `Contents/Resources`. |
| `FileTypes` | Collection of file extensions and their settings. |
| `OnError` | Optional error event. Methods also return a result. |

</details>

<details>
<summary><strong>FileTypes item properties</strong></summary>

| Property | Setting |
|---|---|
| `Enabled` | Default: `True`. Disabled items are excluded from registration and generation. |
| `Extension` | Required, e.g. `.mynote`. A missing leading dot is added. |
| `Description` | Document display name, e.g. `My Notepad document`. |
| `MimeType` | Required on Linux, e.g. `application/x-my-notepad`. |
| `TypeIdentifier` | Required on macOS, e.g. `org.example.notepad.document`. |
| `WindowsIcon` | Optional `.ico` path or Windows icon resource reference. |
| `LinuxIcon` | Optional SVG or 128-pixel PNG path, or installed icon-theme name. |
| `MacIcon` | Optional icon filename in the bundle's Resources directory, e.g. `note.icns`. |
| `Role` | macOS role: `farEditor` (default), `farViewer`, or `farNone`. |
| `OpenArguments` | Optional arguments before the filename, e.g. `--`. FileAss adds the filename, so omit `%1` and `%f`. Linux items must use the same arguments. |

</details>

For custom icons on both platforms, set `WindowsIcon` to `icons/note.ico`
and `LinuxIcon` to `icons/note.svg`. Relative paths resolve beside the
executable, so distribute those icon files with your application. All settings
are saved in the form's `.lfm`.

## Register and remove

Call this from an explicit install action, such as a button click.
Declare `Outcome` as `TFileAssResult` from `FATypes`:

```pascal
Outcome := FileAssMan1.RegisterAll;
if not Outcome.Succeeded then
  ShowMessage(Outcome.Message);
```

`UnregisterAll` takes it all out again. Nothing is registered at startup, and
the user's chosen default application is never replaced.

Everything FileAss installs is named after your `ApplicationID`: the `.desktop`
entry, MIME package and icons on Linux, the ProgIDs and capability keys on
Windows. That is how `UnregisterAll` finds it later, whatever the file types
are by then, and how `RegisterAll` cleans up after a file type you have since
dropped. So keep the ID the same from release to release. On Windows a ProgID
that carries your ID in its name but was not made by FileAss is left alone,
and `RegisterAll` says so.

macOS requires application-bundle deployment rather than runtime registration.

## Export association files for an installer

`RegisterAll` installs associations on the current system. Alternatively,
`GenerateDeploymentFiles` exports files your installer or system package can
install, using the same Object Inspector settings. It does not build an
installer, run an installation script, or change the current associations.

| Platform | Exported files |
|---|---|
| Windows | An application-ID `.reg` file containing extension, document name, icon path, and open-command entries. Referenced icons must be distributed separately. |
| Linux | A `.desktop` application entry, MIME XML defining the file types, and document icon resources when configured with icon files. |
| macOS | `Info.plist` document-type metadata for an application bundle. Tested on macOS 15: a document macOS opens with the program reaches the running copy. |

Each export also includes `manifest.txt`, listing the generated files.
The Linux `.desktop` entry tells the desktop how to launch your application
with files and lists its supported MIME types for **Open With**. It does not
start your application automatically at login.

Set `ExecutablePath` to the intended installed executable before exporting:

```pascal
Outcome := FileAssMan1.GenerateDeploymentFiles(OutputDirectory);
```

The demo's **Export** button demonstrates this using the demo executable's
current location. Export is optional if your application uses runtime
registration instead. The installer decides how to install the exported files.

## Application launchers and icons

On Linux, set **ShowInApplicationMenu = True** and optionally
**LinuxApplicationIcon**, then call `RegisterAll`. This makes the existing
desktop entry visible in the Applications menu. `UnregisterAll` removes the
entry and its icon. The demo's **Add to Applications menu** checkbox
applies this option when you register or export.

Registering writes the types and the launcher and refreshes the desktop's
caches, which is what makes them take effect. The status reports a cache
older than the files, so a repair knows to run the refresh again. Which
program opens a type is the user's choice unless **ClaimDefault = True**,
which also names this program as the default for its own types, the way
`xdg-mime default` does, and reports any other program chosen there as
needing repair. Leave it off for types other programs commonly handle,
and turn it on for a type that is the program's own.

Exports use the same settings. A Linux installer can install the generated
`applications/*.desktop` entry and icon resources, and optionally place a copy
of that entry on the user's desktop. FileAss does not place desktop shortcuts
automatically, and the desktop may require the user to trust the copied launcher.
These launchers do not enable startup at login.

On macOS, **MacApplicationIcon** adds `CFBundleIconFile` to the exported
`Info.plist`. The installer supplies the `.app` bundle and its icon. FileAss does
not create a bundle or desktop alias. How the icon looks in Finder has not
been checked yet. Windows
exports continue to contain associations, and Start-menu and desktop shortcuts are
handled by the Windows installer.

## Single-instance applications

Drop `TFileAssInstance` on the main form, set **Enabled = True**, and either
link its **FileAssMan** property or set its own **ApplicationID**.
The default **fimSingleInstance** mode quietly terminates secondary launches.

For forwarding, choose **fimForwardParameters** and assign **OnParameters**.
Set **FileAssMan.SupportsMultipleFiles = True** if your app accepts batches.
The event receives a parameter list, the sender's working directory, and an
`Initial` flag. Use the same handler for initial and forwarded launches.
Relative filenames are relative to the supplied directory.

**AutoReady = True** delivers after normal form creation. For additional
initialization, set it to `False` and set **ReadyForParameters = True** when
ready. Forwarded requests remain queued during initialization.

<details>
<summary><strong>Instance properties and events</strong></summary>

| Property or event | Purpose |
|---|---|
| `Enabled` | Start automatically when the form loads. Default `False`. Explicit `Start` is also available. |
| `FileAssMan` | Optional reference supplying the application ID. |
| `ApplicationID` | Stable reverse-domain ID when no FileAssMan is linked. |
| `Mode` | `fimSingleInstance` ignores secondary launches, `fimForwardParameters` queues their parameters. |
| `HandleFileOpenEvents` | Default `True`. Routes LCL file-open/drop events through the same ready-gated handler. Disable if already handling those events yourself. |
| `AutoReady` | Default `True`. Set `False` for explicit readiness control. |
| `ReadyForParameters` | Gates event delivery without releasing instance ownership. |
| `IncludeInitialParameters` | Default `True`. Initial parameters use the same event. |
| `AutoTerminateSecondary` | Default `True`. Set `False` to control secondary shutdown yourself. |
| `OnParameters` | Handle the supplied parameters. Copy the list if retaining it after the event. |
| `OnActivateRequested` | A forwarded launch has no parameters. By default the form component restores its owner form. |
| `OnSecondaryInstance` | Runs in the secondary process after ignoring or queuing its launch. |
| `OnError` | Reports failed startup or delivery. Unhandled errors display a dialog in GUI applications. |

`Role` and `LastResult` report startup status. A queued request does not
confirm that the application opened a document. Independent requests may
arrive in a different order, but each request preserves its own parameter list.
Callbacks run on the GUI thread. Set readiness to `False` to pause delivery.
If other work runs in `FormCreate`, skip it when `Role <> firPrimary`.

The FCL transport uses temporary files. Instance ownership uses an OS-held
lock released when the process exits, including a crash, and a leftover lock
file does not prevent startup. Forwarded requests still in the inbox remain for the next
primary. Windows, Linux and macOS have been tested - on a Mac: slow starts,
fifty launches at once, a killed primary, and documents opened by macOS.

</details>

## File manager menu entries

`TFileAssMenu` puts one entry in the file manager's right-click menu, such as
**Open MyApp Here**, that starts a program. Drop it on a form, set `Caption`,
and tick the places in `ShowOn`. Nothing changes on the system until your
program calls `Install`, from a button or an installer action, and `Uninstall`
takes it out again. Use one component for each entry. Right-click it in the
form designer to check the settings or preview the files and registry
values it would write.

```pascal
Outcome := FileAssMenu1.Install;
if not Outcome.Succeeded then
  ShowMessage(Outcome.Message);
```

The program receives the folder or files as its parameters, after any
`Arguments`, so read them the usual way:

```pascal
for I := 1 to ParamCount do
  OpenFolderOrFile(ParamStr(I));
```

<details>
<summary><strong>Menu properties</strong></summary>

| Property | Setting |
|---|---|
| `Caption` | Required. The text in the menu, such as `Open MyApp Here`. |
| `ShowOn` | Default `[fmpFolder, fmpInsideFolder]`. `fmpFolder` is a selected folder, `fmpInsideFolder` the empty space of the folder being shown, `fmpFile` selected files. |
| `FileExtensions` | With `fmpFile`, only these, such as `.md;.txt`. Blank means every file. |
| `ExecutablePath` | The program to start. Blank means the running program. |
| `Arguments` | Put before the folder or file names, such as `--new-window`. Quote an argument with spaces. |
| `Hint` | Optional tooltip, shown by Nemo and Caja. |
| `LinuxIcon` | An icon-theme name, or an SVG or 128-pixel PNG file (installed into the user's icon theme). Blank shows none. |
| `WindowsIcon` | An `.ico` file or a resource such as `C:\App\app.exe,0`. Blank uses the program's own icon. |
| `MenuID` | Names what is installed, so `Uninstall` finds it again. Blank makes one from the program's file name and the `Caption`. Set your own, such as `org.example.myapp.openhere`, if the caption may change. |
| `OnError` | Optional error event. Methods also return a result. |

</details>

`GetStatus` and `IsInstalled` tell whether the entry is in place, and
`Install` run again after a change replaces it. `FileAssMenuList` lists every
entry FileAss has installed for the user, by any program, and
`FileAssMenuRemove` takes one out by its ID. Without a form,
`InstallFileMenu('Open MyApp Here')` and `RemoveFileMenu('Open MyApp Here')`
from `FAMenuCore` do the whole job for the running program.

**Linux.** FileAss writes an action for each file manager it finds: Nemo and
Caja actions, a Nautilus script and Dolphin service menus, all under the
user's data folder and each marked with the `MenuID`. A file of the same name
that it did not write is left alone and that file manager is skipped.
Nautilus lists entries under **Scripts**. Dolphin shows a folder entry on the
empty space too, and matches files by MIME type, so an extension no type knows
is reported. Thunar keeps its actions in one shared file and is not supported.

**Windows.** The entry is written for the current user under
`HKEY_CURRENT_USER\Software\Classes`, as a verb on `Directory`,
`Directory\Background`, and `*` or `SystemFileAssociations\<extension>`. No
administrator rights are needed. With several items selected Explorer starts
the program once for each, while Linux file managers pass them all in one launch.
On Windows 11 such entries appear under **Show more options**. The short menu
needs a packaged app with a shell extension, which is outside what FileAss does.

**macOS** has no per-user menu of this kind, and `Install` says so.

## Console applications

A program with no forms creates the same classes the components are made of:
**TFileAssManager** from **FACore** for the file types (`TFileAssMan` is that
class on the palette), **TFileAssInstanceManager** from **FAInstanceCore**
for the single instance, and **TFileAssMenuManager** from **FAMenuCore** for
menu entries. None of them needs the LCL.

For the instance manager: configure its ID, mode, and events, call `Start`, set readiness,
and call `Poll` from the application's loop. `Start` returns `firPrimary`,
`firSecondary`, or `firFailed`, and console code decides whether to exit.
[FileAssConsole.lpr](demo/ConsoleExample/FileAssConsole.lpr) demonstrates this:
run `FileAssConsole listen`, then `FileAssConsole -- "a document"` in another
terminal. It also demonstrates association registration without a form.

Thumbnail registration is a possible future option. It is not implemented.

## Tested on

| | Linux | Windows | macOS |
|---|---|---|---|
| Tested on | Mint, Cinnamon desktop | Windows 10, and Wine | Sequoia 15, Intel, in a virtual machine |
| Built with | Lazarus trunk, FPC 3.3.1 | the same, cross-compiled | Lazarus 4.8, FPC 3.2.4 |
| Core unit tests | ✅ | ✅ | ✅ |
| Register and remove file types | ✅ | ✅ | not how a Mac does it - see the next row |
| Installer export | ✅ `.desktop`, MIME, icons | ✅ `.reg` | ✅ `Info.plist`, accepted by Apple's `plutil` |
| Document icons show in the file manager | ✅ | ✅ | not checked yet |
| One instance: unit tests | ✅ | ✅ | ✅ |
| Fifty copies started at once pick one primary and lose nothing | ✅ | ✅ | ✅ |
| Launches queued while the first copy is still starting | ✅ | ✅ | ✅ |
| A killed primary releases the instance, and its queue is kept | ✅ | ✅ | ✅ |
| A document opened by the system is passed to the running copy | ✅ | ✅ | ✅ |
| The demo, clicked through by hand | ✅ | ✅ | not yet |
| Right-click menu entries | ✅ Nemo. Caja, Nautilus and Dolphin files are written but not yet tried in those file managers | ✅ Windows 11, in Explorer's menu under Show more options, on a folder, inside one and on a file type | not supported |

Still wanted: the demo clicked through in Finder on a real Mac (and how the
document icons look there), Apple Silicon, file types and the single
instance on Windows 11, and file managers other than Cinnamon's. Test
reports are welcome in the [issues](../../issues).

The demo on macOS, where file types come from the app bundle:

![The demo on macOS](images/macos/demo.png)

Copyright (c) 2026 Tony Stone.
