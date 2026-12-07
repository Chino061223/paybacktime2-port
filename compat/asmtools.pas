{ asmtools - Traducción a Pascal de ASMTOOLS.ASM y ROUTE.ASM (PaybackTime 2).

  Los originales son rutinas en ensamblador 386 de 16 bits, enlazadas desde
  VARUNIT.PAS con las directivas $L ASMTOOLS.OBJ y $L ROUTE.OBJ.  No pueden ejecutarse
  en un sistema de 64 bits, así que se reescribieron instrucción por
  instrucción, conservando:

  * la aritmética de 16 bits de los desplazamientos (los registros SI/DI
    "dan la vuelta" al pasar de 65535 a 0),
  * las restas de 16 y 32 bits sobre varios píxeles a la vez (el juego
    oscurece dos o cuatro píxeles con una sola instrucción SUB, y el
    "préstamo" pasa de un píxel al siguiente),
  * los detalles raros del original (por ejemplo la tabla light_level de
    inter_low_level se desborda en una posición y eso afecta al resultado).

  Cada procedimiento se exporta con un nombre público (PT2_*) y VARUNIT lo
  declara como "external name", así que el código original del juego no
  cambia: solo cambia de dónde sale la rutina. }
{$mode objfpc}{$H-}
{$R-}{$Q-}
unit asmtools;

interface

{ No se declara nada aquí a propósito: las rutinas se exportan con
  "public name 'PT2_...'" y cada programa las sigue declarando como en el
  original (ahora "external name 'PT2_...'"), así no hay conflictos de
  nombres con las declaraciones del juego. }

implementation

uses dosemu;

{ acceso a memoria emulada con desplazamiento de 16 bits }
function RB(s, o: Word): Byte; inline; begin Result := LinPtr(s, o)^; end;
procedure WB(s, o: Word; v: Byte); inline; begin LinPtr(s, o)^ := v; end;
function RW(s, o: Word): Word; inline;
begin
  Result := Word(RB(s, o)) or (Word(RB(s, Word(o + 1))) shl 8);
end;
procedure WW(s, o: Word; v: Word); inline;
begin
  WB(s, o, Lo(v));
  WB(s, Word(o + 1), Hi(v));
end;
function RD(s, o: Word): LongWord; inline;
begin
  Result := LongWord(RW(s, o)) or (LongWord(RW(s, Word(o + 2))) shl 16);
end;
procedure WD(s, o: Word; v: LongWord); inline;
begin
  WW(s, o, Word(v));
  WW(s, Word(o + 2), Word(v shr 16));
end;

var
  fastp_toseg, fastp_gseg, fastp_iseg: Word;

{ ------------------------------------------------------------------------ }
{ wipe: REP MOVSD de "amount" dobles palabras de seg1:off1 a seg2:off2       }
procedure Wipe(seg1, seg2, off1, off2, amount: Word); public name 'PT2_WIPE';
var si, di: Word; n: Word;
begin
  si := off1; di := off2;
  for n := 1 to amount do
  begin
    WD(seg2, di, RD(seg1, si));
    Inc(si, 4); Inc(di, 4);
  end;
end;

{ put2d: copia un bloque de 8x8 restando "decment" a cada grupo de 4 píxeles }
procedure Put2d(toseg1, cord1, gfxseg1, gfxofs1: Word; decment: LongInt); public name 'PT2_PUT2D';
var si, di: Word; row: Integer;
begin
  if gfxofs1 = 0 then decment := 0;
  di := cord1; si := gfxofs1;
  for row := 1 to 8 do
  begin
    WD(toseg1, di, RD(gfxseg1, si) - LongWord(decment));
    Inc(di, 4); Inc(si, 4);
    WD(toseg1, di, RD(gfxseg1, si) - LongWord(decment));
    Inc(di, 4); Inc(si, 4);
    Inc(di, 312); Inc(si, 312);
  end;
end;

{ clear / clear1: REP STOSD con EAX=0 }
procedure Clear(segm, siz: Word); public name 'PT2_CLEAR';
var di, n: Word;
begin
  di := 0;
  for n := 1 to siz do
  begin
    WD(segm, di, 0);
    Inc(di, 4);
  end;
end;

procedure Clear1(segm, of1, siz: Word); public name 'PT2_CLEAR1';
var di, n: Word;
begin
  di := of1;
  for n := 1 to siz do
  begin
    WD(segm, di, 0);
    Inc(di, 4);
  end;
end;

procedure InitFastp586(toseg, gseg, iseg: Word); public name 'PT2_INIT_FASTP_586';
begin
  fastp_toseg := toseg;
  fastp_gseg := gseg;
  fastp_iseg := iseg;
end;

{ Dibujo de sprites comprimidos: la tabla de información (iseg) contiene
  pares (salto, cantidad de píxeles) por cada tramo; los píxeles se copian
  oscurecidos restando "light" (en DOS, de dos en dos con SUB AX,light). }
procedure SpriteRuns(light, toseg, di, times, si, bx, gseg, iseg: Word);
var cx, skip: Word; dx: Word;
begin
  dx := times;
  repeat
    skip := RW(iseg, bx);
    cx := RW(iseg, Word(bx + 2));
    Inc(di, skip);
    Inc(bx, 4);
    if (cx and 1) <> 0 then
    begin
      WB(toseg, di, Byte(RB(gseg, si) - Lo(light)));
      Inc(di); Inc(si);
    end;
    cx := cx shr 1;
    while cx <> 0 do
    begin
      WW(toseg, di, Word(RW(gseg, si) - light));
      Inc(di, 2); Inc(si, 2);
      Dec(cx);
    end;
    Dec(dx);
  until dx = 0;
end;

procedure Fastp586(light, cord, times, gfxofs, infofs: Word); public name 'PT2_FASTP_586';
begin
  { DEC DX / JNZ: con times=0 el original daría 65536 vueltas }
  SpriteRuns(light, fastp_toseg, Word(cord + 2433), times, gfxofs, infofs,
             fastp_gseg, fastp_iseg);
end;

procedure Fastp(light, toseg, cord, times, gfxofs, infofs, gseg, iseg: Word); public name 'PT2_FASTP';
begin
  { INC DX / CMP DX,times / JB: al menos una vuelta }
  if times = 0 then times := 1;
  SpriteRuns(light, toseg, Word(cord + 2433), times, gfxofs, infofs, gseg, iseg);
end;

{ inter_low_level: interpolación de luz sobre un rombo isométrico de 15 filas }
procedure InterLowLevel(l_t, l_l, l_r, l_b: LongInt; coord, gfxofs: Word); public name 'PT2_INTER_LOW_LEVEL';
const
  l_modifier = 52000;
var
  L: array[0..31] of LongInt;   { light_level (30 posiciones + desbordamiento) }
  eax, ebx, esi, edx, ecx: LongInt;
  k, b, rows: Integer;
  di, si: Word;
  cl, px: Byte;
  i: Integer;
begin
  FillChar(L, SizeOf(L), 0);
  { parte superior }
  eax := l_t + l_modifier;
  ebx := l_t - l_l;
  esi := l_t - l_r;
  edx := eax;
  ebx := SarLongInt(ebx, 3);
  esi := SarLongInt(esi, 3);
  for k := 0 to 7 do
  begin
    L[k] := eax; L[k + 15] := edx;
    eax := eax - ebx; edx := edx - esi;
  end;
  { parte inferior }
  eax := l_l + l_modifier;
  ebx := SarLongInt(l_l - l_b, 3);
  esi := SarLongInt(l_r - l_b, 3);
  edx := l_r + l_modifier;
  for k := 8 to 15 do
  begin
    L[k] := eax; L[k + 15] := edx;   { L[15] pisa el primer valor del lado derecho, como en el original }
    eax := eax - ebx; edx := edx - esi;
  end;

  di := Word(14 + 2433 + 20 * 290 + coord);
  si := gfxofs;
  cl := 4;
  b := 0;
  for rows := 1 to 15 do
  begin
    ecx := cl;
    eax := (L[b] - L[b + 15]) div ecx;    { IDIV: cociente truncado hacia cero }
    edx := L[b];
    for i := 1 to cl do
    begin
      px := RB(fastp_gseg, si);
      px := Byte(px - Byte(10 - Byte(LongWord(edx) shr 16)));
      WB(fastp_toseg, di, px);
      edx := edx - eax;
      Inc(di); Inc(si);
    end;
    Inc(b);
    if rows < 8 then
    begin
      Inc(di, 290 - 2); Dec(di, cl); Inc(cl, 4);
    end
    else if rows = 8 then
    begin
      Inc(di, 290 - 2); Dec(di, cl); Inc(cl, 4);
      Dec(cl, 8); Inc(di, 4);
    end
    else
    begin
      Inc(di, 290 + 2); Dec(di, cl); Dec(cl, 4);
    end;
  end;
end;

{ Texto con la fuente proporcional del juego (6x7 píxeles por carácter,
  imagen de la fuente de 770 bytes de ancho). }
procedure FontCommon(x, y, stseg, stofs, fontseg, toseg, col, bcol, len: Word;
                     transparent, shaded: Boolean);
var di, si, bx: Word; n, row, pxi: Integer; ch, al, dh: Byte;
begin
  if len = 0 then exit;
  di := Word(y * 320 + x);
  bx := Word(stofs + 1);
  n := len and $FF;
  if n = 0 then n := 256;          { DEC CL / JNZ }
  while n > 0 do
  begin
    ch := RB(stseg, bx);
    si := ch;
    if ch <> 0 then si := Word(si - 32);
    si := Word(si shl 3);
    for row := 7 downto 1 do
    begin
      dh := row;
      for pxi := 1 to 6 do
      begin
        al := RB(fontseg, si);
        Inc(si);
        if al <> 0 then
        begin
          al := Lo(col);
          if shaded then al := Byte(al - dh);
          WB(toseg, di, al);
        end
        else if not transparent then
          WB(toseg, di, Lo(bcol));
        Inc(di);
      end;
      Inc(di, 314);
      Inc(si, 764);
    end;
    Dec(di, 2234);
    Inc(bx);
    Dec(n);
  end;
end;

procedure FontXY(x, y, stseg, stofs, fontseg, toseg, col, bcol, len: Word); public name 'PT2_FONTXY';
begin
  FontCommon(x, y, stseg, stofs, fontseg, toseg, col, bcol, len, False, False);
end;

procedure FontXYT(x, y, stseg, stofs, fontseg, toseg, col, len: Word); public name 'PT2_FONTXYT';
begin
  FontCommon(x, y, stseg, stofs, fontseg, toseg, col, 0, len, True, False);
end;

procedure SFontXY(x, y, stseg, stofs, fontseg, toseg, col, bcol, len: Word); public name 'PT2_SFONTXY';
begin
  FontCommon(x, y, stseg, stofs, fontseg, toseg, col, bcol, len, False, True);
end;

procedure SFontXYT(x, y, stseg, stofs, fontseg, toseg, col, len: Word); public name 'PT2_SFONTXYT';
begin
  FontCommon(x, y, stseg, stofs, fontseg, toseg, col, 0, len, True, True);
end;

{ move_custom: copia hacia adelante en bloques de 4, luego 2 y 1 bytes }
procedure MoveCustom(var source, dest; amount: Word); public name 'PT2_MOVE_CUSTOM';
var s, d: PByte; i: Word;
begin
  s := @source; d := @dest;
  for i := 1 to amount shr 2 do
  begin
    PLongWord(d)^ := PLongWord(s)^;
    Inc(s, 4); Inc(d, 4);
  end;
  if (amount and 2) <> 0 then
  begin
    PWord(d)^ := PWord(s)^;
    Inc(s, 2); Inc(d, 2);
  end;
  if (amount and 1) <> 0 then d^ := s^;
end;

{ vidmode: INT 10h AH=0 }
procedure VidMode(mode: Word); public name 'PT2_VIDMODE';
begin
  BiosSetMode(mode);
end;

{ ------------------------------------------------------------------------ }
{ ROUTE.ASM: búsqueda de rutas en 8 direcciones por recorrido en profundidad.
  ownseg (fs) guarda, por cada casilla (y*128+x), la menor cantidad de pasos
  conocida (palabra en 2*casilla); en +30000 la dirección tomada en cada paso
  de la ruta actual y en +50000 la mejor ruta hasta el destino. mapseg (gs)
  tiene 0 en las casillas transitables. }
var
  r_fs, r_gs, r_lx, r_dist: Word;

procedure Route8(bx, cl, dx: Word);
const
  Off: array[0..7] of SmallInt = (-128, 1, 128, -1, -127, 129, 127, -129);
  Dir: array[0..7] of Word = (0, 2, 4, 6, 1, 3, 5, 7);
var di, nb: Word; k: Integer;
begin
  WW(r_fs, Word(bx shl 1), dx);
  WB(r_fs, Word(dx + 30000), Lo(cl));
  if bx = r_lx then
  begin
    di := dx;
    if di <> 0 then      { (con dx=0 el original recorrería 65535 posiciones) }
      repeat
        WW(r_fs, Word(di + 50000), RW(r_fs, Word(di + 30000)));
        Dec(di);
      until di = 0;
    r_dist := dx;
  end;
  if Word(dx + 1) >= r_dist then exit;
  for k := 0 to 7 do
  begin
    nb := Word(bx + Off[k]);
    if (RW(r_fs, Word((bx shl 1) + 2 * Off[k])) > Word(dx + 1)) and (RB(r_gs, nb) = 0) then
      Route8(nb, Dir[k], Word(dx + 1));
  end;
end;

function RouteStart(seg1, seg2, x, y, lx1, ly1, maxdist: Word): Word; public name 'PT2_ROUTESTART';
begin
  r_dist := maxdist;
  r_fs := seg1;
  r_gs := seg2;
  r_lx := Word((ly1 shl 7) + lx1);
  Route8(Word((y shl 7) + x), 0, 0);
  Result := r_dist;
end;

end.
