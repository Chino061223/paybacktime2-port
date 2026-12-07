{ memory - Sustituto de la unidad Memory de Turbo Vision (Turbo Pascal 7).
  SBUNIT la incluye pero solo la usaba para MemAlloc en el búfer DMA, que el
  port ya no necesita. }
{$mode objfpc}
unit memory;

interface

function MemAlloc(size: LongWord): Pointer;

implementation

function MemAlloc(size: LongWord): Pointer;
begin
  Result := System.GetMem(size);
end;

end.
