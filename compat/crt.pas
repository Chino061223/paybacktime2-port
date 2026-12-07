{ crt - Sustituto de la unidad CRT de Turbo Pascal para el port.

  Teclado y pausas pasan por dosemu (ventana SDL2) en lugar de la terminal,
  igual que en DOS, donde CRT leía el teclado mediante la BIOS. La salida de
  texto (WriteLn) sigue yendo a la consola. }
{$mode objfpc}{$H-}
unit crt;

interface

const
  Black = 0; Blue = 1; Green = 2; Cyan = 3; Red = 4; Magenta = 5; Brown = 6;
  LightGray = 7; DarkGray = 8; LightBlue = 9; LightGreen = 10; LightCyan = 11;
  LightRed = 12; LightMagenta = 13; Yellow = 14; White = 15; Blink = 128;

var
  TextAttr: Byte = 7;
  CheckBreak: Boolean = True;
  DirectVideo: Boolean = True;

function ReadKey: Char;
function KeyPressed: Boolean;
procedure Delay(ms: Word);
procedure Sound(hz: Word);
procedure NoSound;
procedure ClrScr;
procedure ClrEol;
procedure GotoXY(x, y: Byte);
function WhereX: Byte;
function WhereY: Byte;
procedure TextColor(c: Byte);
procedure TextBackground(c: Byte);
procedure TextMode(m: Integer);

implementation

uses dosemu;

var
  PendingScan: Byte = 0;

function ReadKey: Char;
var k: Word;
begin
  if PendingScan <> 0 then
  begin
    Result := Chr(PendingScan);
    PendingScan := 0;
    exit;
  end;
  k := BiosReadKey;
  if (k and $FF) = 0 then
  begin
    PendingScan := k shr 8;
    if PendingScan = 0 then PendingScan := 255;
    Result := #0;
  end
  else
    Result := Chr(k and $FF);
end;

function KeyPressed: Boolean;
begin
  Result := (PendingScan <> 0) or BiosKeyReady;
end;

procedure Delay(ms: Word);
var t0: LongWord;
begin
  t0 := TicksMs;
  PresentScreen(False);
  while TicksMs - t0 < ms do
  begin
    PumpEvents;
    SleepMs(1);
    if Headless then break;
  end;
end;

procedure Sound(hz: Word);
begin
end;

procedure NoSound;
begin
end;

procedure ClrScr;
begin
end;

procedure ClrEol;
begin
end;

procedure GotoXY(x, y: Byte);
begin
end;

function WhereX: Byte;
begin
  Result := 1;
end;

function WhereY: Byte;
begin
  Result := 1;
end;

procedure TextColor(c: Byte);
begin
  TextAttr := (TextAttr and $F0) or (c and 15);
end;

procedure TextBackground(c: Byte);
begin
  TextAttr := (TextAttr and $0F) or ((c and 7) shl 4);
end;

procedure TextMode(m: Integer);
begin
  BiosSetMode(3);
end;

end.
