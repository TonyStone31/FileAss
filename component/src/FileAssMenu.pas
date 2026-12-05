unit FileAssMenu;
{$mode objfpc}{$H+}{$codepage utf8}
interface

uses FAMenuCore;

type
  { The component on the palette.  All of it is TFileAssMenuManager in
    FAMenuCore, which a program with no forms can create for itself.
    Dropping it on a form changes nothing; call Install. }
  TFileAssMenu = class(TFileAssMenuManager)
  end;

implementation

end.
