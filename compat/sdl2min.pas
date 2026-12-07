{ sdl2min - Enlace mínimo a SDL2 para el port de PaybackTime 2.

  Solo se declaran las funciones que usa la capa de compatibilidad, para no
  depender de paquetes de terceros: basta con tener instalada la biblioteca
  SDL2 (libsdl2-dev en Debian/Ubuntu, SDL2.dll en Windows). }
{$mode objfpc}{$H+}
unit sdl2min;

interface

const
{$ifdef windows}
  SDLLIB = 'SDL2.dll';
{$else}
  SDLLIB = 'SDL2';
{$endif}

  SDL_INIT_TIMER = $00000001;
  SDL_INIT_AUDIO = $00000010;
  SDL_INIT_VIDEO = $00000020;

  SDL_WINDOWPOS_CENTERED = $2FFF0000;
  SDL_WINDOW_RESIZABLE   = $00000020;
  SDL_WINDOW_HIDDEN      = $00000008;

  SDL_RENDERER_ACCELERATED  = $00000002;
  SDL_RENDERER_PRESENTVSYNC = $00000004;

  SDL_PIXELFORMAT_ARGB8888 = $16362004;
  SDL_TEXTUREACCESS_STREAMING = 1;

  SDL_QUIT_EV  = $100;
  SDL_KEYDOWN  = $300;
  SDL_KEYUP    = $301;

  KMOD_LSHIFT = $0001;
  KMOD_RSHIFT = $0002;
  KMOD_LCTRL  = $0040;
  KMOD_RCTRL  = $0080;
  KMOD_LALT   = $0100;
  KMOD_RALT   = $0200;
  KMOD_CAPS   = $2000;
  KMOD_SHIFT  = KMOD_LSHIFT or KMOD_RSHIFT;
  KMOD_CTRL   = KMOD_LCTRL or KMOD_RCTRL;
  KMOD_ALT    = KMOD_LALT or KMOD_RALT;

  AUDIO_U8  = $0008;
  AUDIO_S16 = $8010;

type
  PSDL_Window = Pointer;
  PSDL_Renderer = Pointer;
  PSDL_Texture = Pointer;

  TSDL_Rect = record
    x, y, w, h: LongInt;
  end;
  PSDL_Rect = ^TSDL_Rect;

  TSDL_KeyboardEvent = record
    type_: LongWord;
    timestamp: LongWord;
    windowID: LongWord;
    state: Byte;
    repeat_: Byte;
    padding2, padding3: Byte;
    scancode: LongInt;
    sym: LongInt;
    mod_: Word;
    unused: LongWord;
  end;

  TSDL_Event = record
    case LongInt of
      0: (type_: LongWord);
      1: (key: TSDL_KeyboardEvent);
      2: (padding: array[0..55] of Byte);
  end;

  TSDL_AudioCallback = procedure(userdata: Pointer; stream: PByte; len: LongInt); cdecl;

  TSDL_AudioSpec = record
    freq: LongInt;
    format: Word;
    channels: Byte;
    silence: Byte;
    samples: Word;
    padding: Word;
    size: LongWord;
    callback: TSDL_AudioCallback;
    userdata: Pointer;
  end;

function SDL_Init(flags: LongWord): LongInt; cdecl; external SDLLIB;
procedure SDL_Quit; cdecl; external SDLLIB;
procedure SDL_QuitSubSystem(flags: LongWord); cdecl; external SDLLIB;
procedure SDL_DestroyWindow(window: PSDL_Window); cdecl; external SDLLIB;
procedure SDL_DestroyRenderer(renderer: PSDL_Renderer); cdecl; external SDLLIB;
procedure SDL_DestroyTexture(texture: PSDL_Texture); cdecl; external SDLLIB;
function SDL_GetError: PChar; cdecl; external SDLLIB;
function SDL_SetHint(name, value: PChar): LongInt; cdecl; external SDLLIB;
function SDL_CreateWindow(title: PChar; x, y, w, h: LongInt; flags: LongWord): PSDL_Window; cdecl; external SDLLIB;
procedure SDL_SetWindowTitle(window: PSDL_Window; title: PChar); cdecl; external SDLLIB;
procedure SDL_ShowWindow(window: PSDL_Window); cdecl; external SDLLIB;
function SDL_CreateRenderer(window: PSDL_Window; index: LongInt; flags: LongWord): PSDL_Renderer; cdecl; external SDLLIB;
function SDL_RenderSetLogicalSize(renderer: PSDL_Renderer; w, h: LongInt): LongInt; cdecl; external SDLLIB;
function SDL_CreateTexture(renderer: PSDL_Renderer; format: LongWord; access, w, h: LongInt): PSDL_Texture; cdecl; external SDLLIB;
function SDL_UpdateTexture(texture: PSDL_Texture; rect: PSDL_Rect; pixels: Pointer; pitch: LongInt): LongInt; cdecl; external SDLLIB;
function SDL_SetRenderDrawColor(renderer: PSDL_Renderer; r, g, b, a: Byte): LongInt; cdecl; external SDLLIB;
function SDL_RenderClear(renderer: PSDL_Renderer): LongInt; cdecl; external SDLLIB;
function SDL_RenderCopy(renderer: PSDL_Renderer; texture: PSDL_Texture; src, dst: PSDL_Rect): LongInt; cdecl; external SDLLIB;
procedure SDL_RenderPresent(renderer: PSDL_Renderer); cdecl; external SDLLIB;
function SDL_PollEvent(event: Pointer): LongInt; cdecl; external SDLLIB;
procedure SDL_Delay(ms: LongWord); cdecl; external SDLLIB;
function SDL_GetModState: LongWord; cdecl; external SDLLIB;
function SDL_GetTicks: LongWord; cdecl; external SDLLIB;
function SDL_OpenAudioDevice(device: PChar; iscapture: LongInt; desired, obtained: Pointer; allowed_changes: LongInt): LongWord; cdecl; external SDLLIB;
procedure SDL_PauseAudioDevice(dev: LongWord; pause_on: LongInt); cdecl; external SDLLIB;
procedure SDL_LockAudioDevice(dev: LongWord); cdecl; external SDLLIB;
procedure SDL_UnlockAudioDevice(dev: LongWord); cdecl; external SDLLIB;
procedure SDL_CloseAudioDevice(dev: LongWord); cdecl; external SDLLIB;

implementation

end.
