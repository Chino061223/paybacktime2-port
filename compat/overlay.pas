{ overlay - Sustituto de la unidad Overlay de Turbo Pascal.

  En DOS, 3DGAME.EXE no cabía en 640 KB y cargaba partes de su código desde
  3DGAME.OVR (o desde memoria EMS) bajo demanda. En un sistema moderno todo el
  programa está en memoria, así que estas rutinas no hacen nada. }
{$mode objfpc}
unit overlay;

interface

const
  ovrOk = 0; ovrError = -1; ovrNotFound = -2; ovrNoMemory = -3;
  ovrIOError = -4; ovrNoEMSDriver = -5; ovrNoEMSMemory = -6;

var
  OvrResult: Integer = 0;

procedure OvrInit(const fname: ShortString);
procedure OvrInitEMS;
function OvrGetBuf: LongInt;
procedure OvrSetBuf(size: LongInt);
procedure OvrClearBuf;

implementation

procedure OvrInit(const fname: ShortString); begin OvrResult := ovrOk; end;
procedure OvrInitEMS; begin OvrResult := ovrOk; end;
function OvrGetBuf: LongInt; begin Result := 0; end;
procedure OvrSetBuf(size: LongInt); begin end;
procedure OvrClearBuf; begin end;

end.
