# Compila el port de PaybackTime 2 en Windows (64 bits).
#
# Mismos pasos que scripts/build-linux.sh:
#   1. Descarga el codigo original en el commit fijado en scripts/upstream.env.
#   2. Conversion automatica con tools/convertir.py.
#   3. Aplica patches/port.patch.
#   4. Compila con Free Pascal (win64) y copia SDL2.dll.
#   5. Arma dist\paybacktime2\ con los ejecutables y los datos del juego.
#
# Requisitos (ver docs/BUILD_WINDOWS.md):
#   - Git for Windows          https://git-scm.com/download/win
#   - Python 3                 https://www.python.org/downloads/windows/
#   - Free Pascal 3.2.2 win64  https://www.freepascal.org/download.html
#
# Uso (desde la raiz del repositorio):
#   powershell -ExecutionPolicy Bypass -File scripts\build-windows.ps1 [-Limpiar]
param([switch]$Limpiar)

$ErrorActionPreference = 'Stop'
$Raiz  = Split-Path -Parent $PSScriptRoot
Set-Location $Raiz
$Build = Join-Path $Raiz 'build'
$Dist  = Join-Path $Raiz 'dist\paybacktime2'
$SdlVersion = '2.30.0'
$SdlUrl = "https://github.com/libsdl-org/SDL/releases/download/release-$SdlVersion/SDL2-$SdlVersion-win32-x64.zip"

function Paso($m)  { Write-Host "`n==> $m" -ForegroundColor Cyan }
function Falla($m) { Write-Host "ERROR: $m" -ForegroundColor Red; exit 1 }
function Ejecutar($exe, [string[]]$argumentos) {
    & $exe @argumentos
    if ($LASTEXITCODE -ne 0) { Falla "fallo: $exe $($argumentos -join ' ')" }
}

if ($Limpiar) {
    Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Build, (Join-Path $Raiz 'dist')
}

# --- scripts/upstream.env ---------------------------------------------------
$cfg = @{}
Get-Content scripts\upstream.env | Where-Object { $_ -match '^\s*([A-Z_]+)=(.*)$' } |
    ForEach-Object { $null = $_ -match '^\s*([A-Z_]+)=(.*)$'; $cfg[$Matches[1]] = $Matches[2].Trim() }

Paso 'Comprobando dependencias'
foreach ($p in 'git', 'fpc') {
    if (-not (Get-Command $p -ErrorAction SilentlyContinue)) { Falla "falta '$p' en el PATH (ver docs/BUILD_WINDOWS.md)" }
}
$Python = $null
foreach ($p in 'python', 'py', 'python3') {
    $c = Get-Command $p -ErrorAction SilentlyContinue
    # el "python" falso de la Microsoft Store abre la tienda: se descarta
    if ($c -and $c.Source -notmatch 'WindowsApps') { $Python = $c.Source; break }
}
if (-not $Python) { Falla 'falta Python 3 en el PATH (ver docs/BUILD_WINDOWS.md)' }
$fpcVer = (& fpc -iV); $fpcCpu = (& fpc -iTP)
Write-Host "fpc $fpcVer ($fpcCpu), $(& $Python --version), $(& git --version)"
if ($fpcCpu -ne 'x86_64') {
    Write-Host 'AVISO: fpc no es el compilador de 64 bits; se usara -Px86_64 (requiere el instalador win64 de FPC)' -ForegroundColor Yellow
}

Paso "Obteniendo el codigo original ($($cfg.UPSTREAM_COMMIT))"
$Up = Join-Path $Build 'upstream'
if (-not (Test-Path (Join-Path $Up '.git'))) {
    New-Item -ItemType Directory -Force $Build | Out-Null
    Ejecutar git @('clone', '--quiet', $cfg.UPSTREAM_URL, $Up)
}
& git -C $Up fetch --quiet origin $cfg.UPSTREAM_COMMIT 2>$null
Ejecutar git @('-C', $Up, '-c', 'advice.detachedHead=false', 'checkout', '--quiet', $cfg.UPSTREAM_COMMIT)

Paso 'Conversion automatica (tools/convertir.py)'
$Src = Join-Path $Build 'src'
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Src
Ejecutar $Python @('tools\convertir.py', (Join-Path $Up 'src'), $Src)

Paso 'Aplicando cambios manuales (patches/port.patch)'
Ejecutar git @('apply', '--directory=build/src', '-p1', '--whitespace=nowarn', 'patches/port.patch')

Paso "Descargando SDL2 $SdlVersion (SDL2.dll)"
$SdlDir = Join-Path $Build "SDL2-$SdlVersion"
if (-not (Test-Path (Join-Path $SdlDir 'SDL2.dll'))) {
    New-Item -ItemType Directory -Force $SdlDir | Out-Null
    $zip = Join-Path $Build 'sdl2.zip'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -Uri $SdlUrl -OutFile $zip -UseBasicParsing
    Expand-Archive -Force $zip $SdlDir
}

Paso 'Compilando con Free Pascal'
$Obj = Join-Path $Build 'obj'
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue $Obj
New-Item -ItemType Directory -Force $Obj, $Dist | Out-Null
$Compat = Join-Path $Raiz 'compat'
$Programas = [ordered]@{
    'pt2'      = 'paybacktime2'   # menu principal (PT2.EXE)
    '3dgame'   = 'pt2-3dgame'     # la batalla (GAMEDATA\GAME1.DAT)
    'grouped'  = 'pt2-grouped'    # cuartel general / equipos (GAME2.DAT)
    'weaponed' = 'pt2-weaponed'   # tienda de armas (GAME3.DAT)
    'itemed'   = 'pt2-itemed'     # tienda de objetos y armaduras (GAME4.DAT)
    'mapedit'  = 'pt2-mapedit'    # editor de mapas (GAME5.DAT)
    'setup'    = 'pt2-setup'      # configuracion de sonido (SETUP.EXE)
}
Push-Location $Src
try {
    foreach ($f in $Programas.Keys) {
        $exe = Join-Path $Dist ($Programas[$f] + '.exe')
        Write-Host "  $f.pas -> $($Programas[$f]).exe"
        $log = Join-Path $Obj "$f.log"
        & fpc -Px86_64 -Twin64 -Mtp -O1 -v0 "-Fu$Compat" "-Fi$Compat" "-FU$Obj" "-o$exe" "$f.pas" *> $log
        if ($LASTEXITCODE -ne 0) { Get-Content $log -Tail 20; Falla "no compilo $f.pas (log: $log)" }
    }
} finally { Pop-Location }
Copy-Item (Join-Path $SdlDir 'SDL2.dll') $Dist

Paso 'Copiando los datos del juego'
Get-ChildItem (Join-Path $Up 'data') | Where-Object {
    $_.Name -notmatch '\.(exe|obj|tpu|bat)$' -and $_.Name -ne 'launcher'
} | ForEach-Object { Copy-Item -Recurse -Force $_.FullName $Dist }
$leeme = Join-Path $Raiz 'docs\LEEME-dist.txt'
if (Test-Path $leeme) { Copy-Item $leeme (Join-Path $Dist 'LEEME.txt') }

Paso 'Listo'
Write-Host "Juego compilado en: $Dist"
Write-Host "Para jugar:         $Dist\paybacktime2.exe"
