{ dosemu - Capa de compatibilidad DOS para el port de PaybackTime 2.

  El código original (Turbo Pascal 7, modo real de 16 bits) accede al
  hardware directamente: memoria por segmento:desplazamiento, la memoria de
  video VGA en A000:0000, los puertos del DAC de paleta, la fuente de la BIOS
  en F000:FA6E y las interrupciones de teclado (INT 16h) y video (INT 10h).

  Esta unidad imita exactamente esas piezas sobre un sistema moderno:

  * Un arreglo de 1 MB + 64 KB ("memoria real") donde viven la VGA, la
    fuente de la BIOS y los bloques pedidos con GetMem.  Así la aritmética de
    segmentos del juego (seg*16+ofs) sigue funcionando sin cambios.
  * Las variables globales y locales de Pascal no están en ese arreglo; para
    ellas Seg() devuelve un "segmento virtual" ($C000-$EFFF) que apunta a la
    variable real y Ofs() devuelve 0.
  * La VGA (modo 13h, 320x200, 256 colores) se muestra en una ventana SDL2.
  * El teclado de SDL2 se convierte a códigos de exploración del PC (set 1)
    y se entrega como lo haría la BIOS.

  Las funciones Seg, Ofs, Ptr, GetMem y FreeMem tienen el mismo nombre que las
  de la unidad System: al usar esta unidad, las del juego quedan redirigidas
  sin modificar el código original. }
{$mode objfpc}{$H-}
{$inline on}
unit dosemu;

interface

const
  REALMEM_SIZE = $120000;     { 1 MB + 64 KB de memoria convencional + margen }
  HOSTSEG_BASE = $C000;       { segmentos virtuales para variables de Pascal }
  HOSTSEG_COUNT = $3000;

var
  DosError: Integer = 0;
  RealMem: PByte;             { memoria "real" emulada }
  VgaMode: Word = 3;          { modo de video actual (3 = texto, $13 = VGA) }
  VgaPalette: array[0..767] of Byte;   { DAC de 6 bits por componente }

{ --- Memoria --------------------------------------------------------------- }
function Seg(const x): Word;
function Ofs(const x): Word;
function Ptr(s, o: Word): Pointer;
procedure GetMem(var p; size: LongWord);
procedure FreeMem(var p; size: LongWord);
function MemB(s, o: Word): PByte; inline;
function MemW(s, o: Word): PWord; inline;
function MemL(s, o: Word): PLongWord; inline;
function LinPtr(s, o: Word): PByte; inline;

{ --- Puertos de E/S (solo los que usa el juego) ---------------------------- }
procedure OutPortB(port: Word; value: Byte);
procedure OutPortW(port: Word; value: Word);
function InPortB(port: Word): Byte;

{ --- BIOS / DOS ------------------------------------------------------------ }
procedure BiosSetMode(mode: Word);                { INT 10h, AH=0 }
function BiosReadKey: Word;                       { INT 16h, AH=0: AH=scan, AL=ascii }
procedure BiosReadKeyTo(var al, ah);              { INT 16h, AH=0 guardando AL y AH }
function BiosKeyReady: Boolean;                   { INT 16h, AH=1 }
function BiosPeekKey: Word;
procedure BiosFlushKeys;
procedure VRetrace;                               { espera un retrazo vertical (70 Hz) }
procedure WaitRetraces(n: LongInt);
procedure SleepMs(ms: LongWord);
function TicksMs: LongWord;
procedure PumpEvents;
procedure PresentScreen(force: Boolean);

{ --- Archivos: rutas DOS (C:\X\Y.DAT) a rutas reales sin distinguir mayúsculas }
function DosFn(const name: ShortString): ShortString;
procedure Assign(var f: File; const name: ShortString);
procedure Assign(var f: Text; const name: ShortString);
procedure ChDir(const name: ShortString);
procedure MkDir(const name: ShortString);
procedure Rename(var f: File; const name: ShortString);
{ INT 21h AH=4Eh/4Fh: nombre encontrado (8.3, mayúsculas, ASCIIZ de 13 bytes)
  en "dta"; devuelven 0 si hay archivo y 18 ("no more files") si no }
function DosFindFirst(const spec: ShortString; dta: PByte): Word;
function DosFindNext(dta: PByte): Word;

procedure SetByte(var x; b: Byte);   { MOV variable,AH de los bloques asm }

{ --- Funciones de Turbo Pascal que no existen en Free Pascal --------------- }
function MemAvail: LongInt;
function MaxAvail: LongInt;

{ --- Exec de la unidad Dos: ejecuta los otros programas del juego ---------- }
procedure Exec(const path, cmdline: ShortString);
function DosExitCode: Word;
procedure SwapVectors;
procedure VideoShutdown;

{ --- Utilidades para pruebas y automatización ------------------------------ }
procedure SaveScreenshot(const fname: string);
function Headless: Boolean;

implementation

uses sdl2min, sysutils, classes, process;

{$I font8x8.inc}

{ ============================ Memoria ===================================== }

var
  HeapNextPara: LongWord = $0100;   { siguiente párrafo libre del montículo emulado }
  HeapLastPara: LongWord = 0;
  HeapLastSize: LongWord = 0;
  HostBase: array[0..HOSTSEG_COUNT-1] of PByte;
  HostCount: LongInt = 0;
  { tabla hash dirección -> segmento virtual }
  HashKey: array[0..16383] of PtrUInt;
  HashVal: array[0..16383] of Word;

function LinPtr(s, o: Word): PByte; inline;
begin
  { $C000-$EFFF: variables de Pascal; $F000 en adelante sigue siendo la
    memoria emulada (ROM de la BIOS, por ejemplo la fuente en F000:FA6E) }
  if (s >= HOSTSEG_BASE) and (s < HOSTSEG_BASE + HOSTSEG_COUNT) then
    Result := HostBase[s - HOSTSEG_BASE] + o
  else
    Result := RealMem + (LongWord(s) shl 4 + o);
end;

function MemB(s, o: Word): PByte; inline;
begin
  Result := LinPtr(s, o);
end;

function MemW(s, o: Word): PWord; inline;
begin
  Result := PWord(LinPtr(s, o));
end;

function MemL(s, o: Word): PLongWord; inline;
begin
  Result := PLongWord(LinPtr(s, o));
end;

function HostSegFor(p: PByte): Word;
var h: LongWord;
begin
  h := (PtrUInt(p) shr 2) and 16383;
  while HashKey[h] <> 0 do
  begin
    if HashKey[h] = PtrUInt(p) then exit(HashVal[h]);
    h := (h + 1) and 16383;
  end;
  if HostCount >= HOSTSEG_COUNT then
  begin
    { se reutilizan los segmentos virtuales más antiguos }
    FillChar(HashKey, SizeOf(HashKey), 0);
    HostCount := 0;
    h := (PtrUInt(p) shr 2) and 16383;
  end;
  HostBase[HostCount] := p;
  HashKey[h] := PtrUInt(p);
  HashVal[h] := HOSTSEG_BASE + HostCount;
  Result := HOSTSEG_BASE + HostCount;
  Inc(HostCount);
end;

function InArena(p: PByte): Boolean; inline;
begin
  Result := (p >= RealMem) and (p < RealMem + REALMEM_SIZE);
end;

function Seg(const x): Word;
var p: PByte;
begin
  p := @x;
  if InArena(p) then
    Result := Word((p - RealMem) shr 4)
  else
    Result := HostSegFor(p);
end;

function Ofs(const x): Word;
var p: PByte;
begin
  p := @x;
  if InArena(p) then
    Result := Word((p - RealMem) and 15)
  else
    Result := 0;
end;

function Ptr(s, o: Word): Pointer;
begin
  Result := LinPtr(s, o);
end;

procedure GetMem(var p; size: LongWord);
var paras: LongWord;
begin
  paras := (size + 15) shr 4;
  if HeapNextPara + paras > $A000 then
  begin
    WriteLn(StdErr, 'dosemu: memoria convencional agotada (', size, ' bytes)');
    Halt(203);
  end;
  Pointer(p) := RealMem + HeapNextPara shl 4;
  FillChar(Pointer(p)^, paras shl 4, 0);
  HeapLastPara := HeapNextPara;
  HeapLastSize := paras;
  Inc(HeapNextPara, paras);
end;

procedure FreeMem(var p; size: LongWord);
var q: PByte;
begin
  q := PByte(Pointer(p));
  { como el montículo de TP: si se libera el último bloque, se recupera }
  if InArena(q) and (LongWord((q - RealMem) shr 4) = HeapLastPara) then
    HeapNextPara := HeapLastPara;
end;

{ ============================ Video ======================================= }

{ Modos soportados:
  * 13h: 320x200, 256 colores, un byte por píxel en A000:0000 (el juego).
  * 12h: 640x480, 16 colores en 4 planos de bits (el lanzador PT2.EXE).
    En la VGA real cada escritura en A000 va a los planos que habilita el
    registro "Map Mask" del secuenciador (puerto 3C4h, índice 2).  Aquí el
    juego escribe en la memoria emulada y, cada vez que cambia la máscara o
    se muestra la pantalla, los bytes modificados se copian a los planos
    habilitados (ver PlanarCommit). }

var
  SdlReady: Boolean = False;
  SdlFailed: Boolean = False;
  Window: PSDL_Window;
  Renderer: PSDL_Renderer;
  Tex13, Tex12: PSDL_Texture;
  Pixels: array[0..640*480-1] of LongWord;
  ScrW: LongInt = 320;
  ScrH: LongInt = 200;
  LastPresent: LongWord = 0;
  NextRetrace: LongWord = 0;
  RetraceAcc: LongWord = 0;     { milésimas acumuladas para 70 Hz exactos }
  DacWriteIndex, DacReadIndex: Word;
  DacWriteComp, DacReadComp: Byte;
  RetraceToggle: Boolean = False;
  HeadlessMode: Boolean = False;
  FastMode: Boolean = False;
  SeqIndex: Byte = 0;
  MapMask: Byte = 15;
  Planes: array[0..3, 0..38399] of Byte;
  Shadow: array[0..38399] of Byte;

const
  { paleta del controlador de atributos tras INT 10h modo 12h }
  AttrPal: array[0..15] of Byte = (0, 1, 2, 3, 4, 5, $14, 7, $38, $39, $3A, $3B, $3C, $3D, $3E, $3F);

function Headless: Boolean;
begin
  Result := HeadlessMode;
end;

procedure InitVideo;
begin
  if SdlReady or SdlFailed or HeadlessMode then exit;
  SDL_SetHint('SDL_RENDER_SCALE_QUALITY', '0');
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_TIMER) <> 0 then
  begin
    WriteLn(StdErr, 'dosemu: no se pudo iniciar SDL2: ', SDL_GetError);
    SdlFailed := True;
    exit;
  end;
  { los dos modos se veían en monitores 4:3 (en 320x200 cada píxel era 1.2
    veces más alto que ancho), así que la ventana siempre es 4:3 }
  Window := SDL_CreateWindow('PaybackTime 2', SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                             960, 720, SDL_WINDOW_RESIZABLE);
  Renderer := SDL_CreateRenderer(Window, -1, SDL_RENDERER_ACCELERATED);
  if Renderer = nil then Renderer := SDL_CreateRenderer(Window, -1, 0);
  SDL_RenderSetLogicalSize(Renderer, 1280, 960);
  Tex13 := SDL_CreateTexture(Renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING, 320, 200);
  Tex12 := SDL_CreateTexture(Renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING, 640, 480);
  SdlReady := (Window <> nil) and (Renderer <> nil) and (Tex13 <> nil) and (Tex12 <> nil);
  if not SdlReady then
  begin
    WriteLn(StdErr, 'dosemu: error de SDL2: ', SDL_GetError);
    SdlFailed := True;
  end;
end;

{ Lleva a los planos lo que el programa escribió en A000 desde la última vez.
  Después, la ventana A000 se rellena con el contenido de los planos de la
  nueva máscara (con varios planos, con su AND), para detectar los cambios
  siguientes: una escritura que no cambia ningún plano no hace falta verla. }
procedure PlanarCommit(newMask: Byte);
var i, p: LongInt; v, a: Byte; win: PByte;
begin
  win := RealMem + $A0000;
  for i := 0 to 38399 do
  begin
    v := win[i];
    if v <> Shadow[i] then
      for p := 0 to 3 do
        if (MapMask and (1 shl p)) <> 0 then Planes[p, i] := v;
  end;
  MapMask := newMask and 15;
  for i := 0 to 38399 do
  begin
    a := $FF;
    for p := 0 to 3 do
      if (MapMask and (1 shl p)) <> 0 then a := a and Planes[p, i];
    if MapMask = 0 then a := 0;
    win[i] := a;
    Shadow[i] := a;
  end;
end;

procedure ConvertFrame;
var i, x, y: LongInt; c: Byte; vga: PByte; pal: array[0..255] of LongWord;
  b0, b1, b2, b3: Byte; bit: Byte;
  function C6(v: Byte): LongWord; inline;
  begin
    v := v and 63;
    Result := (LongWord(v) shl 2) or (v shr 4);
  end;
begin
  for i := 0 to 255 do
    pal[i] := $FF000000 or (C6(VgaPalette[i*3]) shl 16) or (C6(VgaPalette[i*3+1]) shl 8) or C6(VgaPalette[i*3+2]);
  vga := RealMem + $A0000;
  case VgaMode of
    $13:
      begin
        ScrW := 320; ScrH := 200;
        for i := 0 to 320*200-1 do
        begin
          c := vga[i];
          Pixels[i] := pal[c];
        end;
      end;
    $12:
      begin
        ScrW := 640; ScrH := 480;
        PlanarCommit(MapMask);
        for y := 0 to 479 do
          for x := 0 to 79 do
          begin
            i := y * 80 + x;
            b0 := Planes[0, i]; b1 := Planes[1, i]; b2 := Planes[2, i]; b3 := Planes[3, i];
            for bit := 0 to 7 do
            begin
              c := ((b0 shr (7 - bit)) and 1) or (((b1 shr (7 - bit)) and 1) shl 1)
                or (((b2 shr (7 - bit)) and 1) shl 2) or (((b3 shr (7 - bit)) and 1) shl 3);
              Pixels[y * 640 + x * 8 + bit] := pal[AttrPal[c]];
            end;
          end;
      end;
  else
    begin
      ScrW := 320; ScrH := 200;
      FillChar(Pixels, 320*200*4, 0);
    end;
  end;
end;

procedure PresentScreen(force: Boolean);
var now: LongWord; r: TSDL_Rect; tex: PSDL_Texture;
begin
  if HeadlessMode then exit;
  if not SdlReady then
  begin
    if (VgaMode <> $13) and (VgaMode <> $12) then exit;
    InitVideo;
    if not SdlReady then exit;
  end;
  now := SDL_GetTicks;
  if (not force) and (now - LastPresent < 15) then exit;
  LastPresent := now;
  ConvertFrame;
  if ScrW = 640 then tex := Tex12 else tex := Tex13;
  SDL_UpdateTexture(tex, nil, @Pixels, ScrW*4);
  SDL_SetRenderDrawColor(Renderer, 0, 0, 0, 255);
  SDL_RenderClear(Renderer);
  r.x := 0; r.y := 0; r.w := 1280; r.h := 960;
  SDL_RenderCopy(Renderer, tex, nil, @r);
  SDL_RenderPresent(Renderer);
end;

procedure SaveScreenshot(const fname: string);
var f: File; hdr: string; i: LongInt; buf: array of Byte;
begin
  ConvertFrame;
  SetLength(buf, ScrW*ScrH*3);
  for i := 0 to ScrW*ScrH-1 do
  begin
    buf[i*3]   := (Pixels[i] shr 16) and $FF;
    buf[i*3+1] := (Pixels[i] shr 8) and $FF;
    buf[i*3+2] := Pixels[i] and $FF;
  end;
  hdr := 'P6'#10 + IntToStr(ScrW) + ' ' + IntToStr(ScrH) + #10'255'#10;
  System.Assign(f, fname);
  Rewrite(f, 1);
  BlockWrite(f, hdr[1], Length(hdr));
  BlockWrite(f, buf[0], Length(buf));
  Close(f);
end;

procedure BiosSetMode(mode: Word);
var i: LongInt;
begin
  VgaMode := mode and $7F;
  if (mode and $80) = 0 then
    FillChar((RealMem + $A0000)^, 65536, 0);
  if VgaMode = $12 then
  begin
    if (mode and $80) = 0 then FillChar(Planes, SizeOf(Planes), 0);
    FillChar(Shadow, SizeOf(Shadow), 0);
    MapMask := 15;
    { paleta EGA por defecto en las 16 entradas del DAC que usa el modo 12h }
    for i := 0 to 15 do
    begin
      VgaPalette[AttrPal[i]*3]   := ((i shr 2) and 1) * 42 + ((i shr 3) and 1) * 21;
      VgaPalette[AttrPal[i]*3+1] := ((i shr 1) and 1) * 42 + ((i shr 3) and 1) * 21;
      VgaPalette[AttrPal[i]*3+2] := (i and 1) * 42 + ((i shr 3) and 1) * 21;
    end;
  end;
  if (VgaMode = $13) or (VgaMode = $12) then InitVideo;
  PresentScreen(True);
end;

{ ============================ Teclado ===================================== }

const
  KEYQ_SIZE = 64;

var
  KeyQ: array[0..KEYQ_SIZE-1] of Word;
  KeyHead, KeyTail: LongInt;
  ScriptKeys: array of AnsiString;   { PT2_KEYS: teclas simuladas para pruebas }
  ScriptPos: LongInt = 0;
  ScriptWaitUntil: LongWord = 0;
  ShotDir: string = '';

procedure PushKey(k: Word);
var n: LongInt;
begin
  n := (KeyTail + 1) mod KEYQ_SIZE;
  if n = KeyHead then exit;   { búfer lleno: la BIOS pitaba y descartaba }
  KeyQ[KeyTail] := k;
  KeyTail := n;
end;

{ Conversión de códigos SDL (USB HID) a códigos de exploración del PC (set 1) }
function SdlToPcScan(sc: LongInt): Byte;
const
  Letters: array[0..25] of Byte = (30,48,46,32,18,33,34,35,23,36,37,38,50,49,24,25,16,19,31,20,22,47,17,45,21,44);
begin
  case sc of
    4..29: Result := Letters[sc - 4];
    30..38: Result := sc - 28;          { 1..9 }
    39: Result := 11;                   { 0 }
    40: Result := 28;                   { Enter }
    41: Result := 1;                    { Esc }
    42: Result := 14;                   { Retroceso }
    43: Result := 15;                   { Tab }
    44: Result := 57;                   { Espacio }
    45: Result := 12; 46: Result := 13; 47: Result := 26; 48: Result := 27;
    49: Result := 43; 51: Result := 39; 52: Result := 40; 53: Result := 41;
    54: Result := 51; 55: Result := 52; 56: Result := 53;
    57: Result := 58;                   { Bloq Mayús }
    58..67: Result := sc + 1;           { F1..F10 = 59..68 }
    68: Result := 87; 69: Result := 88; { F11, F12 }
    73: Result := 82; 74: Result := 71; 75: Result := 73; 76: Result := 83;
    77: Result := 79; 78: Result := 81; 79: Result := 77; 80: Result := 75;
    81: Result := 80; 82: Result := 72;
    84: Result := 53; 85: Result := 55; 86: Result := 74; 87: Result := 78; 88: Result := 28;
    89: Result := 79; 90: Result := 80; 91: Result := 81; 92: Result := 75; 93: Result := 76;
    94: Result := 77; 95: Result := 71; 96: Result := 72; 97: Result := 73; 98: Result := 82; 99: Result := 83;
    100: Result := 86;                  { tecla <> de teclados ISO }
  else
    Result := 0;
  end;
end;

{ Carácter ASCII que la BIOS asociaba a cada código (distribución EE. UU.) }
function PcAscii(scan: Byte; shift, ctrl, alt, caps: Boolean): Byte;
const
  Lower: string[58] = #0#27'1234567890-='#8#9'qwertyuiop[]'#13#0'asdfghjkl;''`'#0'\zxcvbnm,./'#0'*'#0' ';
  Upper: string[58] = #0#27'!@#$%^&*()_+'#8#9'QWERTYUIOP{}'#13#0'ASDFGHJKL:"~'#0'|ZXCVBNM<>?'#0'*'#0' ';
var c: Char; isLetter: Boolean;
begin
  Result := 0;
  if (scan = 0) or (scan > 57) then
  begin
    if scan = 74 then Result := Ord('-');
    if scan = 78 then Result := Ord('+');
    exit;
  end;
  if alt then exit;
  c := Lower[scan + 1];
  isLetter := c in ['a'..'z'];
  if ctrl then
  begin
    if isLetter then Result := Ord(c) - 96
    else if scan = 28 then Result := 10;
    exit;
  end;
  if shift xor (caps and isLetter) then c := Upper[scan + 1];
  Result := Ord(c);
end;

procedure HandleKeyDown(sc: LongInt; md: Word);
var scan, ascii: Byte; shift, ctrl, alt: Boolean;
begin
  scan := SdlToPcScan(sc);
  if scan = 0 then exit;
  shift := (md and KMOD_SHIFT) <> 0;
  ctrl := (md and KMOD_CTRL) <> 0;
  alt := (md and KMOD_ALT) <> 0;
  ascii := PcAscii(scan, shift, ctrl, alt, (md and KMOD_CAPS) <> 0);
  { F1..F10 con Shift/Ctrl/Alt cambian de código, igual que en la BIOS }
  if (scan >= 59) and (scan <= 68) then
  begin
    if shift then scan := scan + 25
    else if ctrl then scan := scan + 35
    else if alt then scan := scan + 45;
  end
  else if alt and (ascii = 0) and (scan >= 2) and (scan <= 13) then
    scan := scan + 118;
  PushKey(Word(scan) shl 8 or ascii);
end;

function KeyNameToCode(const s: string): Word;
var t: string; i: LongInt;
const
  Names: array[0..17] of string[8] = ('enter','esc','space','up','down','left','right','tab','bs',
                                      'f1','f2','f3','f4','f5','f6','f7','f8','f9');
  Codes: array[0..17] of Word = ($1C0D,$011B,$3920,$4800,$5000,$4B00,$4D00,$0F09,$0E08,
                                 $3B00,$3C00,$3D00,$3E00,$3F00,$4000,$4100,$4200,$4300);
begin
  t := LowerCase(s);
  for i := 0 to High(Names) do
    if t = Names[i] then exit(Codes[i]);
  if t = 'f10' then exit($4400);
  if t = 'pgup' then exit($4900);
  if t = 'pgdn' then exit($5100);
  if t = 'home' then exit($4700);
  if t = 'end' then exit($4F00);
  if t = 'del' then exit($5300);
  if t = 'ins' then exit($5200);
  if (Length(s) = 1) then
  begin
    for i := 1 to 57 do
      if Chr(PcAscii(i, False, False, False, False)) = s[1] then
        exit(Word(i) shl 8 or Ord(s[1]));
    for i := 1 to 57 do
      if Chr(PcAscii(i, True, False, False, False)) = s[1] then
        exit(Word(i) shl 8 or Ord(s[1]));
  end;
  WriteLn(StdErr, 'dosemu: tecla desconocida en PT2_KEYS: ', s);
  Result := 0;
end;

{ PT2_KEYS="enter esc wait:500 shot:menu x"  (pruebas automáticas, IA, fuzzing) }
procedure RunScript;
var tok: string; k: Word;
begin
  while (ScriptPos <= High(ScriptKeys)) and (KeyHead = KeyTail) do
  begin
    if TicksMs < ScriptWaitUntil then exit;
    tok := ScriptKeys[ScriptPos];
    Inc(ScriptPos);
    if Copy(tok, 1, 5) = 'wait:' then
      ScriptWaitUntil := TicksMs + StrToIntDef(Copy(tok, 6, 255), 0)
    else if Copy(tok, 1, 5) = 'shot:' then
      SaveScreenshot(ShotDir + Copy(tok, 6, 255) + '.ppm')
    else if tok = 'quit' then
      Halt(0)
    else
    begin
      k := KeyNameToCode(tok);
      if k <> 0 then PushKey(k);
    end;
  end;
  if (ScriptPos > High(ScriptKeys)) and (Length(ScriptKeys) > 0) and HeadlessMode
     and (KeyHead = KeyTail) then
  begin
    { sin más teclas en modo sin ventana: el programa terminaría esperando }
    if GetEnvironmentVariable('PT2_SHOT_AT_END') <> '' then
      SaveScreenshot(GetEnvironmentVariable('PT2_SHOT_AT_END'));
    Halt(0);
  end;
end;

{ Área de datos de la BIOS 0040:0017: estado de Mayús, Ctrl y Alt }
procedure UpdateShiftFlags;
var m: LongWord; f: Byte;
begin
  m := SDL_GetModState;
  f := 0;
  if (m and KMOD_RSHIFT) <> 0 then f := f or 1;
  if (m and KMOD_LSHIFT) <> 0 then f := f or 2;
  if (m and KMOD_CTRL) <> 0 then f := f or 4;
  if (m and KMOD_ALT) <> 0 then f := f or 8;
  if (m and KMOD_CAPS) <> 0 then f := f or $40;
  RealMem[$417] := f;
end;

procedure PumpEvents;
var ev: TSDL_Event;
begin
  if SdlReady then UpdateShiftFlags;
  if SdlReady then
    while SDL_PollEvent(@ev) <> 0 do
      case ev.type_ of
        SDL_QUIT_EV:
          begin
            SDL_Quit;
            Halt(0);
          end;
        SDL_KEYDOWN:
          if ev.key.scancode = 70 then   { Impr Pant: captura de pantalla }
            SaveScreenshot(Format('captura-%d.ppm', [TicksMs]))
          else
            HandleKeyDown(ev.key.scancode, ev.key.mod_);
      end;
  RunScript;
end;

function BiosKeyReady: Boolean;
begin
  PumpEvents;
  PresentScreen(False);
  Result := KeyHead <> KeyTail;
  if not Result then SleepMs(1);
end;

function BiosPeekKey: Word;
begin
  if BiosKeyReady then Result := KeyQ[KeyHead] else Result := 0;
end;

function BiosReadKey: Word;
begin
  PresentScreen(True);
  while True do
  begin
    PumpEvents;
    if KeyHead <> KeyTail then break;
    PresentScreen(False);
    SleepMs(5);
  end;
  Result := KeyQ[KeyHead];
  KeyHead := (KeyHead + 1) mod KEYQ_SIZE;
end;

procedure BiosReadKeyTo(var al, ah);
var k: Word;
begin
  k := BiosReadKey;
  Byte(al) := Lo(k);
  Byte(ah) := Hi(k);
end;

procedure BiosFlushKeys;
begin
  PumpEvents;
  KeyHead := KeyTail;
end;

{ ============================ Tiempo ====================================== }

var
  StartTicks: QWord;

function TicksMs: LongWord;
begin
  if SdlReady then Result := SDL_GetTicks
  else Result := LongWord(GetTickCount64 - StartTicks);
end;

procedure SleepMs(ms: LongWord);
begin
  if FastMode then exit;
  if SdlReady then SDL_Delay(ms) else Sleep(ms);
end;

{ La VGA en modo 13h refresca a 70 Hz; el juego mide el tiempo con eso. }
procedure VRetrace;
var now: LongWord;
begin
  PumpEvents;
  if FastMode then exit;
  now := TicksMs;
  if (NextRetrace = 0) or (LongInt(now - NextRetrace) > 100) then
  begin
    NextRetrace := now;
    RetraceAcc := 0;
  end;
  { 1000/70 = 14.2857 ms: se acumulan las fracciones para no derivar }
  Inc(RetraceAcc, 285714);
  Inc(NextRetrace, 14 + RetraceAcc div 1000000);
  RetraceAcc := RetraceAcc mod 1000000;
  while LongInt(NextRetrace - TicksMs) > 0 do
    SleepMs(1);
  PresentScreen(True);
end;

procedure WaitRetraces(n: LongInt);
begin
  while n > 0 do
  begin
    VRetrace;
    Dec(n);
  end;
end;

{ ============================ Puertos ===================================== }

procedure OutPortB(port: Word; value: Byte);
begin
  case port of
    $3C4: SeqIndex := value;
    $3C5: if (SeqIndex = 2) and (VgaMode = $12) then PlanarCommit(value);
    $3C7: begin DacReadIndex := value; DacReadComp := 0; end;
    $3C8: begin DacWriteIndex := value; DacWriteComp := 0; end;
    $3C9:
      begin
        VgaPalette[(DacWriteIndex and 255) * 3 + DacWriteComp] := value and 63;
        Inc(DacWriteComp);
        if DacWriteComp = 3 then
        begin
          DacWriteComp := 0;
          DacWriteIndex := (DacWriteIndex + 1) and 255;
        end;
      end;
  end;
  { el resto (PIT, PIC, Sound Blaster) no tiene efecto en el port }
end;

procedure OutPortW(port: Word; value: Word);
begin
  { OUT DX,AX escribe AL en el puerto y AH en el siguiente }
  OutPortB(port, Lo(value));
  OutPortB(port + 1, Hi(value));
end;

function InPortB(port: Word): Byte;
begin
  Result := $FF;
  case port of
    $3C9:
      begin
        Result := VgaPalette[(DacReadIndex and 255) * 3 + DacReadComp];
        Inc(DacReadComp);
        if DacReadComp = 3 then
        begin
          DacReadComp := 0;
          DacReadIndex := (DacReadIndex + 1) and 255;
        end;
      end;
    $3DA:
      begin
        { bit 3 = retrazo vertical; se alterna en cada lectura y se duerme
          hasta el siguiente cuadro al "entrar" en el retrazo }
        RetraceToggle := not RetraceToggle;
        if RetraceToggle then
        begin
          VRetrace;
          Result := 8 or 1;
        end
        else
          Result := 0;
      end;
    $60: Result := 0;
  end;
end;

{ ============================ Archivos ==================================== }

{ Busca cada componente de la ruta sin distinguir mayúsculas/minúsculas,
  como hacía DOS.  Si el archivo no existe (se va a crear), el último
  componente se deja en minúsculas. }
function DosFn(const name: ShortString): ShortString;
var
  parts: array of string;
  path, comp, dir: string;
  i, start: LongInt;
  sr: TSearchRec;
  found: Boolean;
begin
  path := name;
  { DOS recibe los nombres como ASCIIZ: todo lo que sigue a un #0 se ignora,
    y tampoco admite espacios al final de un nombre 8.3 }
  i := Pos(#0, path);
  if i > 0 then SetLength(path, i - 1);
  while (Length(path) > 0) and (path[Length(path)] = ' ') do SetLength(path, Length(path) - 1);
  { quitar la unidad (C:) }
  if (Length(path) >= 2) and (path[2] = ':') then Delete(path, 1, 2);
  for i := 1 to Length(path) do
    if path[i] = '\' then path[i] := '/';
  SetLength(parts, 0);
  start := 1;
  for i := 1 to Length(path) + 1 do
    if (i > Length(path)) or (path[i] = '/') then
    begin
      if i > start then
      begin
        SetLength(parts, Length(parts) + 1);
        parts[High(parts)] := Copy(path, start, i - start);
      end;
      start := i + 1;
    end;
  if (Length(path) > 0) and (path[1] = '/') then dir := '/' else dir := '';
  for i := 0 to High(parts) do
  begin
    comp := parts[i];
    if (comp = '.') or (comp = '..') then
    begin
      dir := dir + comp + '/';
      continue;
    end;
    found := False;
    if FindFirst(dir + '*', faAnyFile, sr) = 0 then
    begin
      repeat
        if (sr.Name <> '.') and (sr.Name <> '..') and (CompareText(sr.Name, comp) = 0) then
        begin
          comp := sr.Name;
          found := True;
          break;
        end;
      until FindNext(sr) <> 0;
      FindClose(sr);
    end;
    if not found then comp := LowerCase(comp);
    dir := dir + comp;
    if i < High(parts) then dir := dir + '/';
  end;
  Result := dir;
end;

procedure Assign(var f: File; const name: ShortString);
begin
  System.Assign(f, DosFn(name));
end;

procedure Assign(var f: Text; const name: ShortString);
begin
  System.Assign(f, DosFn(name));
end;

procedure ChDir(const name: ShortString);
begin
  System.ChDir(DosFn(name));
end;

procedure MkDir(const name: ShortString);
begin
  System.MkDir(DosFn(name));
end;

procedure Rename(var f: File; const name: ShortString);
begin
  System.Rename(f, DosFn(name));
end;

procedure SetByte(var x; b: Byte);
begin
  Byte(x) := b;
end;

function MemAvail: LongInt;
begin
  Result := LongInt($A000 - HeapNextPara) * 16;
end;

function MaxAvail: LongInt;
begin
  Result := MemAvail;
end;

procedure VideoShutdown;
begin
  if not SdlReady then exit;
  SDL_DestroyTexture(Tex13);
  SDL_DestroyTexture(Tex12);
  SDL_DestroyRenderer(Renderer);
  SDL_DestroyWindow(Window);
  SDL_QuitSubSystem(SDL_INIT_VIDEO);
  SdlReady := False;
end;

var
  LastExitCode: Word = 0;

{ En DOS, PT2.EXE ejecutaba los demás programas, que se distribuían con
  nombres disfrazados (GAMEDATA\GAME1.DAT es 3DGAME.EXE, etc.).  En el port
  cada uno es un ejecutable propio junto al lanzador. }
function PortProgramFor(const dosname: string): string;
var b: string;
begin
  b := LowerCase(ExtractFileName(StringReplace(dosname, '\', '/', [rfReplaceAll])));
  if b = 'game1.dat' then Result := '3dgame'
  else if b = 'game2.dat' then Result := 'grouped'
  else if b = 'game3.dat' then Result := 'weaponed'
  else if b = 'game4.dat' then Result := 'itemed'
  else if b = 'game5.dat' then Result := 'mapedit'
  else if b = 'game6.dat' then Result := 'viewfile'
  else Result := ChangeFileExt(b, '');
  Result := ExtractFilePath(ParamStr(0)) + 'pt2-' + Result;
{$ifdef windows}
  Result := Result + '.exe';
{$endif}
end;

{ Ejecuta el programa hijo y espera a que termine.  Las teclas simuladas de
  PT2_KEYS son para este proceso; el hijo recibe las de PT2_KEYS_HIJO
  (pruebas automáticas). }
function RunChild(const prog, cmdline: string): Integer;
var p: TProcess; i: Integer; e: string;
begin
  p := TProcess.Create(nil);
  try
    p.Executable := prog;
    p.Parameters.Delimiter := ' ';
    p.Parameters.StrictDelimiter := True;
    p.Parameters.DelimitedText := Trim(cmdline);
    for i := 1 to GetEnvironmentVariableCount do
    begin
      e := GetEnvironmentString(i);
      if Pos('PT2_KEYS=', e) <> 1 then p.Environment.Add(e);
    end;
    p.Environment.Add('PT2_KEYS=' + GetEnvironmentVariable('PT2_KEYS_HIJO'));
    p.Options := [poWaitOnExit];
    p.Execute;
    Result := p.ExitStatus;
  finally
    p.Free;
  end;
end;

procedure Exec(const path, cmdline: ShortString);
var prog: string;
begin
  { las teclas simuladas de PT2_KEYS son para este proceso; el programa
    hijo recibe las de PT2_KEYS_HIJO (pruebas automáticas) }

  prog := PortProgramFor(path);
  if GetEnvironmentVariable('PT2_DEBUG') <> '' then
    WriteLn(StdErr, 'dosemu: Exec ', path, ' -> ', prog, ' ', cmdline);
  if not FileExists(prog) then
  begin
    WriteLn(StdErr, 'dosemu: no existe ', prog, ' (', path, ')');
    LastExitCode := 2;
    DosError := 2;
    exit;
  end;
  { la ventana del lanzador se cierra mientras corre el otro programa,
    igual que en DOS solo había una pantalla }
  VideoShutdown;
  try
    LastExitCode := RunChild(prog, cmdline);
    DosError := 0;
    if GetEnvironmentVariable('PT2_DEBUG') <> '' then
      WriteLn(StdErr, 'dosemu: ', prog, ' terminó con código ', LastExitCode);
  except
    LastExitCode := 255;
    DosError := 2;
  end;
end;

function DosExitCode: Word;
begin
  Result := LastExitCode;
end;

procedure SwapVectors;
begin
end;

var
  FindList: array of string;
  FindPos: LongInt;

function WildMatch(const pat, name: string): Boolean;
var p, n: LongInt;
  function M(pi, ni: LongInt): Boolean;
  begin
    while pi <= Length(pat) do
    begin
      case pat[pi] of
        '*': begin
               while ni <= Length(name) + 1 do
               begin
                 if M(pi + 1, ni) then exit(True);
                 Inc(ni);
               end;
               exit(False);
             end;
        '?': if ni > Length(name) then exit(False);
      else
        if (ni > Length(name)) or (UpCase(pat[pi]) <> UpCase(name[ni])) then exit(False);
      end;
      Inc(pi); Inc(ni);
    end;
    Result := ni > Length(name);
  end;
begin
  p := 1; n := 1;
  Result := M(p, n);
end;

function FindFill(dta: PByte): Word;
var s: string; i: LongInt;
begin
  FillChar(dta^, 13, 0);
  if FindPos > High(FindList) then exit(18);
  s := UpperCase(FindList[FindPos]);
  Inc(FindPos);
  for i := 1 to Length(s) do
    if i <= 12 then dta[i - 1] := Ord(s[i]);
  Result := 0;
end;

function DosFindFirst(const spec: ShortString; dta: PByte): Word;
var path, dir, pat: string; i, j: LongInt; sr: TSearchRec; t: string;
begin
  path := spec;
  i := Pos(#0, path);           { ASCIIZ }
  if i > 0 then SetLength(path, i - 1);
  for i := 1 to Length(path) do if path[i] = '\' then path[i] := '/';
  i := LastDelimiter('/', path);
  if i > 0 then
  begin
    dir := DosFn(Copy(path, 1, i - 1)) + '/';
    pat := Copy(path, i + 1, 255);
  end
  else
  begin
    dir := '';
    pat := path;
  end;
  { DOS: "*.MAP" también encuentra nombres sin extensión solo si el patrón es *.* }
  SetLength(FindList, 0);
  if FindFirst(dir + '*', faAnyFile and not faDirectory, sr) = 0 then
  begin
    repeat
      if ((sr.Attr and faDirectory) = 0) and (Length(sr.Name) <= 12) and WildMatch(pat, sr.Name) then
      begin
        SetLength(FindList, Length(FindList) + 1);
        FindList[High(FindList)] := sr.Name;
      end;
    until FindNext(sr) <> 0;
    FindClose(sr);
  end;
  { orden alfabético para que el resultado no dependa del sistema de archivos }
  for i := 1 to High(FindList) do
    for j := i downto 1 do
      if CompareText(FindList[j - 1], FindList[j]) > 0 then
      begin
        t := FindList[j]; FindList[j] := FindList[j - 1]; FindList[j - 1] := t;
      end;
  FindPos := 0;
  Result := FindFill(dta);
end;

function DosFindNext(dta: PByte): Word;
begin
  Result := FindFill(dta);
end;

{ ============================ Inicio ====================================== }

procedure InitRealMem;
var i: LongInt;
begin
  RealMem := System.GetMem(REALMEM_SIZE);
  FillChar(RealMem^, REALMEM_SIZE, 0);
  { fuente 8x8 de la BIOS en F000:FA6E (caracteres 0..127) }
  Move(BiosFont8x8, (RealMem + $FFA6E)^, SizeOf(BiosFont8x8));
  { paleta VGA por defecto: escala de grises hasta que el juego cargue la suya }
  for i := 0 to 255 do
  begin
    VgaPalette[i*3] := i shr 2;
    VgaPalette[i*3+1] := i shr 2;
    VgaPalette[i*3+2] := i shr 2;
  end;
end;

procedure InitScript;
var s, tok: AnsiString; i: LongInt;
begin
  s := GetEnvironmentVariable('PT2_KEYS');
  ShotDir := GetEnvironmentVariable('PT2_SHOTDIR');
  if (ShotDir <> '') and (ShotDir[Length(ShotDir)] <> '/') then ShotDir := ShotDir + '/';
  tok := '';
  for i := 1 to Length(s) + 1 do
    if (i > Length(s)) or (s[i] = ' ') then
    begin
      if tok <> '' then
      begin
        SetLength(ScriptKeys, Length(ScriptKeys) + 1);
        ScriptKeys[High(ScriptKeys)] := tok;
      end;
      tok := '';
    end
    else
      tok := tok + s[i];
end;

initialization
  StartTicks := GetTickCount64;
  HeadlessMode := GetEnvironmentVariable('PT2_HEADLESS') <> '';
  FastMode := GetEnvironmentVariable('PT2_FAST') <> '';
  InitRealMem;
  InitScript;

finalization
  if SdlReady then SDL_Quit;
end.
