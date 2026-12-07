{ sdlaudio - Sustituto de la Sound Blaster para el port de PaybackTime 2.

  El juego original reproducía efectos .SVS (PCM de 8 bits sin signo, mono)
  mediante DMA de la Sound Blaster, a la frecuencia que indicaba cada
  llamada (8000-12000 Hz).  Igual que en el original hay una sola voz: un
  efecto nuevo interrumpe al anterior (el juego enviaba "Halt DMA" antes de
  cada reproducción).  Aquí la voz se remuestrea a la frecuencia de la
  tarjeta de sonido actual desde la función de llamada de SDL2. }
{$mode objfpc}{$H+}
unit sdlaudio;

interface

function AudioInit: Boolean;
procedure AudioPlay(data: PByte; len: LongInt; freq: LongInt);
procedure AudioStop;
procedure AudioDone;

implementation

uses sdl2min, sysutils;

var
  Dev: LongWord = 0;
  OutFreq: LongInt = 44100;
  Voice: array of Byte;
  VoiceLen: LongInt = 0;
  VoicePos: QWord = 0;     { posición en punto fijo 32.32 }
  VoiceStep: QWord = 0;
  Spec, Got: TSDL_AudioSpec;

procedure Callback(userdata: Pointer; stream: PByte; len: LongInt); cdecl;
var out16: PSmallInt; n, i, idx: LongInt;
begin
  out16 := PSmallInt(stream);
  n := len div 2;
  for i := 0 to n - 1 do
  begin
    idx := LongInt(VoicePos shr 32);
    if idx < VoiceLen then
    begin
      out16[i] := (SmallInt(Voice[idx]) - 128) * 160;
      Inc(VoicePos, VoiceStep);
    end
    else
      out16[i] := 0;
  end;
end;

function AudioInit: Boolean;
begin
  Result := Dev <> 0;
  if Result then exit;
  if GetEnvironmentVariable('PT2_HEADLESS') <> '' then exit(False);
  if SDL_Init(SDL_INIT_AUDIO) <> 0 then exit(False);
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.freq := 44100;
  Spec.format := AUDIO_S16;
  Spec.channels := 1;
  Spec.samples := 1024;
  Spec.callback := @Callback;
  Dev := SDL_OpenAudioDevice(nil, 0, @Spec, @Got, 1);   { 1 = permitir otra frecuencia }
  if Dev = 0 then exit(False);
  OutFreq := Got.freq;
  SDL_PauseAudioDevice(Dev, 0);
  Result := True;
end;

procedure AudioPlay(data: PByte; len: LongInt; freq: LongInt);
begin
  if (Dev = 0) or (len <= 0) or (freq <= 0) then exit;
  SDL_LockAudioDevice(Dev);
  SetLength(Voice, len);
  Move(data^, Voice[0], len);
  VoiceLen := len;
  VoicePos := 0;
  VoiceStep := (QWord(freq) shl 32) div QWord(OutFreq);
  SDL_UnlockAudioDevice(Dev);
end;

procedure AudioStop;
begin
  if Dev = 0 then exit;
  SDL_LockAudioDevice(Dev);
  VoiceLen := 0;
  SDL_UnlockAudioDevice(Dev);
end;

procedure AudioDone;
begin
  if Dev <> 0 then SDL_CloseAudioDevice(Dev);
  Dev := 0;
end;

end.
