# Bitácora del port: problemas y soluciones

Registro de los problemas que aparecieron al recompilar PaybackTime 2 y de cómo
se resolvieron, en el orden en que se presentaron.

## 1. Elección del juego y análisis del código

- El repositorio original contiene 44 archivos `.PAS` (Turbo Pascal 7), 6
  archivos `.ASM` y los datos del juego.
- El juego no es un solo ejecutable. Son siete programas que el menú
  (`PT2.EXE`) ejecuta con nombres disfrazados: `GAMEDATA\GAME1.DAT` es la
  batalla, `GAME2.DAT` el cuartel general, etc.
- Para medir el trabajo se contaron las dependencias del hardware: 1227
  accesos `mem[]`, 136 accesos a puertos de E/S y 355 bloques `asm`.

## 2. Estrategia: no tocar el código a mano si se puede automatizar

Editar a mano 1500 líneas sería difícil de revisar y de reproducir. Por eso:

1. el código original se descarga siempre del repositorio oficial, en un
   commit fijo;
2. un script (`tools/convertir.py`) aplica las sustituciones mecánicas;
3. lo que no sigue un patrón va en un parche (`patches/port.patch`) con
   comentarios `{ PORT: ... }`;
4. una capa de compatibilidad (`compat/`) emula DOS, la BIOS y la VGA.

## 3. Problemas de compilación

| Problema | Causa | Solución |
|---|---|---|
| `Identifier not found "AH"` en cientos de bloques `asm` | ensamblador de 16 bits (registros de segmento, `int`) que no existe en 64 bits | patrones comunes → `convertir.py`; el resto traducido a Pascal a mano |
| `SBUNIT.PAS`: código máquina en línea (`inline($..)`) | controlador de la Sound Blaster programado byte a byte | implementación reemplazada por `compat/sdlaudio.pas` |
| `Exit` no funciona en `SBUNIT` y `VARUNIT` | esas unidades declaran una **variable** llamada `exit` | reestructurar con `if` / `goto` |
| `{$L ASMTOOLS.OBJ}`: objetos OMF de 16 bits | el enlazador de 64 bits no los acepta | `ASMTOOLS.ASM` y `ROUTE.ASM` traducidos a Pascal (`compat/asmtools.pas`), exportados como `PT2_*` |
| `routestart` declarado como procedimiento | en ensamblador devolvía el resultado en `AX` | declarado como función |
| `MAPEDIT.PAS`: `duplicate case label` | la etiqueta `#59` aparece dos veces; Turbo Pascal 7 la aceptaba y usaba la primera | se comentó la segunda (nunca se ejecutaba) |
| `memavail`, `maxavail` no existen en FPC | funciones de Turbo Pascal | implementadas en `dosemu` sobre la memoria emulada |
| `Assign` de archivos con tipo usaba el de `System` | la sobrecarga `overload` cedía ante la versión del RTL | `Assign` de `dosemu` sin `overload` |
| Caracteres no ASCII en los parches | el original está en CP437 | los scripts leen y escriben los archivos como bytes (latin-1) |

## 4. Problemas en tiempo de ejecución

| Problema | Causa | Solución |
|---|---|---|
| `File not found 'music\start.svm'` | rutas DOS con `\` y en mayúsculas/minúsculas distintas | `DosFn`: convierte `\`→`/` y busca cada componente sin distinguir mayúsculas |
| `chdir('maps')` fallaba | la carpeta se llama `MAPS` | `ChDir`, `MkDir` y `Rename` también pasan por `DosFn` |
| La lista de mapas salía vacía | el juego pasa los nombres con un `#0` al final (cadena estilo C) | `DosFn` y `DosFindFirst` cortan en `#0` |
| La batalla usaba memoria del menú | `PT2.EXE` reservaba bloques y pasaba sus segmentos por parámetros (`ownseg`, `musaseg`, `tuneseg`); en procesos separados no se comparte memoria | `3dgame` reserva esos bloques por su cuenta |
| Sincronía con la pantalla | el juego espera el retrazado vertical leyendo el puerto 3DAh en un bucle | `InPortB($3DA)` alterna el bit y avanza un reloj de 70 Hz, como la VGA |
| Iluminación por píxel | `inter_low_level` escribía una posición después del final de la tabla `L[15]` y el resultado dependía de ello | la traducción reproduce el mismo desbordamiento |
| Aritmética de 16 bits en el ensamblador | los desplazamientos dan la vuelta (`$FFFF+1 = 0`) dentro del segmento | `asmtools.pas` accede a memoria con `RB/WB/RW/WW`, que respetan el corte en 16 bits |
| El menú principal usa otro modo de video | modo 12h (640x480, 16 colores, **4 planos**) en lugar del 13h | emulación del modo planar con la máscara de planos (3C4h/2) y la paleta de atributos |
| El cuartel general se cerraba al abrirlo desde el menú | el hijo heredaba las teclas simuladas del padre | `Exec` con `TProcess` y un entorno propio (`PT2_KEYS_HIJO`) |
| Textos que leen la ROM de la VGA | algunas rutinas dibujan letras leyendo la fuente de la BIOS en F000:FA6E | se copia `font8x8.inc` a esa dirección al iniciar |
| Fallo de memoria al leer la fuente de la BIOS (F000:FA6E) | `LinPtr` trataba todo segmento desde $C000 como variable de Pascal, y $F000 también caía ahí | solo $C000-$EFFF son variables; $F000 en adelante es memoria emulada. Lo descubrimos al agregar la pantalla de créditos del port, y también afectaba al editor de mapas |
| `No warriors in this unit` | no es un fallo: el equipo *Annihilators* del original tiene 0 soldados | — |

## 5. Pruebas

Para probar sin intervención se añadió un modo sin ventana a `dosemu`
(`PT2_HEADLESS`). Lee una secuencia de teclas de `PT2_KEYS` y guarda capturas
de la pantalla emulada. Con él se recorrió de forma reproducible:

menú → opciones de batalla → selección de mapa → jugadores y dificultad de la
CPU → equipos y soldados → despliegue → batalla isométrica → fin de turno →
turno de la IA → segundo turno.

Las pruebas se hicieron en:

- **CachyOS** (Arch Linux), FPC 3.2.2, SDL2 2.32;
- **Debian 12** en Docker, siguiendo `docs/BUILD_LINUX.md` desde cero
  en una instalación limpia;
- **Windows x86-64**: los ejecutables se compilaron con el RTL win64 de FPC
  y se ejecutaron con Wine y el `SDL2.dll` oficial.

## 6. Créditos del port

En el menú, *Project Credits* muestra la imagen de créditos original del juego
(`gfx\pcdits.svf`). Al presionar una tecla aparece una segunda pantalla con
los créditos del port, agregada en `pt2.pas` (procedimiento `portcredits`).
Se dibuja igual que el resto del menú: el texto se arma plano por plano en el
modo 12h con la fuente 8x8 de la BIOS, así que no hizo falta agregar archivos
de datos. Como esa fuente solo tiene caracteres ASCII, los nombres van sin
acentos.

## 7. Limitaciones conocidas

- **Música**: el reproductor de música (`RADPLAY.ASM`, Reality AdLib Tracker)
  programa directamente el chip de síntesis FM OPL2 de la AdLib. Portarlo
  requiere traducir el reproductor y además emular el chip OPL2. Quedó
  pendiente. Los efectos de sonido sí funcionan.
- **VIEWFILE**: el visor de texto usa el modo de texto 80x25 y el menú no lo
  ejecuta. No se portó.
- Herramientas internas de los autores (`3DSCONV`, `MAPCONV`, `CHOP`…):
  convertían gráficos durante el desarrollo y no forman parte del juego.
