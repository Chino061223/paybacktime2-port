# Compilar en Windows

Para Windows 10 y 11 de 64 bits. El proceso es el mismo que en Linux
([BUILD_LINUX.md](BUILD_LINUX.md)), escrito en PowerShell.

## 1. Instalar las herramientas

| Programa | Descarga | Nota |
|---|---|---|
| Git for Windows | <https://git-scm.com/download/win> | opciones por defecto |
| Python 3 | <https://www.python.org/downloads/windows/> | marque **"Add python.exe to PATH"** |
| Free Pascal 3.2.2 | <https://www.freepascal.org/download.html> → *Windows* → `fpc-3.2.2.win32.and.win64.exe` | por defecto se instala en `C:\FPC\3.2.2` y se añade al PATH |

Con `winget` se puede hacer todo desde la terminal:

```powershell
winget install Git.Git Python.Python.3.12
```

Free Pascal se instala con su instalador (no está en winget).

Abra una **nueva** ventana de PowerShell y compruebe que funcionan:

```powershell
git --version
python --version
fpc -iV          # debe mostrar 3.2.2
```

SDL2 no hace falta instalarlo: el script descarga `SDL2.dll` oficial (versión
2.30.0, 64 bits) de <https://github.com/libsdl-org/SDL/releases>.

## 2. Compilar

```powershell
git clone https://github.com/Chino061223/paybacktime2-port.git paybacktime2-port
cd paybacktime2-port
powershell -ExecutionPolicy Bypass -File scripts\build-windows.ps1
```

`-ExecutionPolicy Bypass` permite ejecutar el script sin cambiar la
configuración de seguridad del sistema. Para empezar de cero, añada `-Limpiar`.

## 3. Jugar

```powershell
dist\paybacktime2\paybacktime2.exe
```

O doble clic en `paybacktime2.exe` dentro de `dist\paybacktime2`. La carpeta es
autocontenida (incluye `SDL2.dll`) y se puede copiar a otra computadora.

## Problemas frecuentes

| Problema | Solución |
|---|---|
| `falta 'fpc' en el PATH` | añada `C:\FPC\3.2.2\bin\i386-win32` al PATH, o reinstale FPC con la opción del PATH |
| `fpc no es el compilador de 64 bits` | normal con el instalador `win32.and.win64`: el script usa `-Px86_64` para generar ejecutables de 64 bits |
| `falta Python 3` | el "python" de la Microsoft Store no sirve; instale el de python.org |
| `no se puede cargar ... la ejecución de scripts está deshabilitada` | use el comando con `-ExecutionPolicy Bypass` |
| Falla la descarga de SDL2 | descargue `SDL2-2.30.0-win32-x64.zip` a mano y extraiga `SDL2.dll` en `build\SDL2-2.30.0\` |
| Windows Defender avisa al abrir el juego | los ejecutables recién compilados no están firmados; elija "Más información → Ejecutar de todas formas" |
