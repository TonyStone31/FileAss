<p align="center">
  <img src="images/fileass.png" width="160" alt="FileAss donkey mascot carrying files">
</p>

# FileAss

### Make your Lazarus program part of the desktop.

Your documents get their own icons and open in your program. A second
launch hands its files to the copy already running. **Open MyApp Here**
shows up when someone right-clicks a folder. Three non-visual components
do it, set up in the Object Inspector, with the same code on Windows and
Linux.

<p align="center">
  <img src="images/linux/menu-on-document.png" width="49%" alt="A file manager showing sample documents with their own icons, and a right-click menu with Open With FileAss Demo and an Edit as Text entry">
  <img src="images/linux/menu-on-folder.png" width="49%" alt="The right-click menu inside a folder with Analyze Disk Usage and Open in VS Code entries added">
</p>

| | Component | What it does | Your code |
|---|---|---|---|
| <img src="component/design/resources/TFileAssMan_200.png" width="36" alt=""> | `TFileAssMan` | Registers your file types with the system: their icons and Open With, and on Linux the default program if you ask for it | `FileAssMan1.RegisterAll;` |
| <img src="component/design/resources/TFileAssInstance_200.png" width="36" alt=""> | `TFileAssInstance` | Keeps one copy of your program running, and passes it the files later launches were given | Set `Enabled` and handle `OnParameters` |
| <img src="component/design/resources/TFileAssMenu_200.png" width="36" alt=""> | `TFileAssMenu` | Adds an entry to the file manager's right-click menu on folders, inside them or on files | `FileAssMenu1.Install;` |

Dropping a component on a form changes nothing on the system. Your program
decides when, usually from an install button or its installer, and each
step has its undo: `UnregisterAll` and `Uninstall`.

## 📦 Get started

1. [Install the two packages](GUIDE.md#install-in-lazarus). The components
   appear on the **FileAss** tab of the palette.
2. Drop the ones you need on the main form and fill in their properties.
   The Object Inspector shows a hint for each one.
3. Call them from your program:

```pascal
procedure TMainForm.InstallClick(Sender: TObject);
begin
  FileAssMan1.RegisterAll;  // .myext files get your icon and open in your program
  FileAssMenu1.Install;     // "Open MyApp Here" in the file manager
end;

// TFileAssInstance: documents opened while the program runs arrive here
procedure TMainForm.FileAssInstance1Parameters(Sender: TObject; Parameters: TStrings;
  const WorkingDirectory: utf8string; Initial: boolean);
var
  I: integer;
begin
  for I := 0 to Parameters.Count - 1 do
    OpenDocument(Parameters[I]);
end;
```

Without a form, one line adds a menu entry for the running program:
`InstallFileMenu('Open MyApp Here');`

The [developer guide](GUIDE.md) has every property and setting, plus
[installer exports](GUIDE.md#export-association-files-for-an-installer),
[application-menu launchers](GUIDE.md#application-launchers-and-icons) and
[console programs](GUIDE.md#console-applications).

## 🎬 The demos

[demo/FileAssDemo.lpi](demo/FileAssDemo.lpi) registers two sample document
types with their own icons. Open the samples from the file manager while it
runs, and they arrive in the copy already open:

<img src="images/linux/demo.png" width="640" alt="The FileAss demo listing two documents it received from the file manager">

[demo/MenuManager/MenuManager.lpi](demo/MenuManager/MenuManager.lpi) is a
small tool for right-click menu entries of your own. It keeps a list,
installs and uninstalls them, and shows every entry FileAss has put on the
system, by any program:

<img src="images/linux/menu-manager.png" width="640" alt="The FileAss menu manager with three entries installed in Nemo">

## ✅ Where it works

| | Linux | Windows | macOS |
|---|---|---|---|
| File types and document icons | ✅ | ✅ | Exports the `Info.plist` for your app bundle |
| One running copy | ✅ | ✅ | ✅ |
| Right-click menu entries | ✅ Nemo. Written for Caja, Nautilus and Dolphin, not yet tried there | ✅ Explorer | Not supported |

Tested on Linux Mint with Cinnamon, Windows 10 and 11, and macOS Sequoia in
a virtual machine. [What was tested and what is still wanted](GUIDE.md#tested-on)
is in the guide, and test reports are welcome in the [issues](../../issues).

## License

[0BSD](LICENSE). Copyright (c) 2026 Tony Stone.
