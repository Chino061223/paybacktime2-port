# Cómo se juega PaybackTime 2

Guía para quien abre el juego por primera vez. El juego original solo traía un
manual en inglés (`docs/PT2TAC.TXT` en el repositorio oficial) y además estaba
incompleto, así que armamos esta guía combinando ese manual con lo que encontramos
leyendo el código y jugando el port. Las teclas las verificamos contra el código
fuente, porque el manual es de una versión anterior y en algunos puntos ya no
coincide (por ejemplo, ahí el menú de acciones aparece a la izquierda y en
esta versión está a la derecha).

Todo el juego se controla con el teclado.

## Índice

1. [La idea del juego](#1-la-idea-del-juego)
2. [Menú principal](#2-menú-principal)
3. [Cuartel general: equipos, soldados y compras](#3-cuartel-general-equipos-soldados-y-compras)
4. [Preparar una batalla](#4-preparar-una-batalla)
5. [Desplegar a los soldados](#5-desplegar-a-los-soldados)
6. [La batalla](#6-la-batalla)
7. [Disparar](#7-disparar)
8. [Después de la batalla](#8-después-de-la-batalla)
9. [Consejos](#9-consejos)
10. [Referencia rápida de teclas](#10-referencia-rápida-de-teclas)

---

## 1. La idea del juego

PaybackTime 2 es un juego de táctica por turnos, parecido a X-COM. Cada jugador
controla un **equipo (unit)** de soldados (**warriors**). Las batallas son en
mapas isométricos con puertas, cajones con objetos, luces y paredes que se
pueden destruir.

- Juegan de 1 a 4 equipos: **Blue**, **Red**, **Green** y **Yellow**. Cada uno
  lo puede controlar una persona o la computadora (CPU), y los humanos juegan
  turnándose en el mismo teclado.
- En su turno, cada soldado gasta **puntos de movimiento (MPs)** para caminar,
  girar, disparar, abrir puertas, etc. Cuando se acaban, ese soldado ya no puede
  hacer nada hasta el siguiente turno.
- Gana el último equipo (o alianza) con soldados vivos.
- Los equipos **se guardan entre partidas**: los soldados que sobreviven ganan
  experiencia y el equipo gana dinero para comprar mejor equipo.

### Atributos de un soldado

| Atributo | Qué significa |
|---|---|
| **HP** (Hit Points) | cuánto daño aguanta antes de morir |
| **MP** (Movement Points) | cuántas acciones puede hacer por turno; disparar cuesta un **porcentaje** de los MPs |
| **RE** (Reactions) | probabilidad de notar a un enemigo que entra en su campo de visión y dispararle en el turno del rival (modo guardia), y de detectar trampas en puertas |
| **FA** (Firing Accuracy) | puntería con armas de fuego y de energía |
| **TA** (Throwing Accuracy) | puntería al lanzar granadas u objetos |
| **MA** (Melee Accuracy) | puntería en combate cuerpo a cuerpo |

La probabilidad de acertar un disparo es aproximadamente
`(FA del soldado + precisión del arma) / 2 − distancia × factor del arma`, y
luego se ajusta por oscuridad, heridas y otros factores.

## 2. Menú principal

Al abrir el juego (`jugar.sh` en Linux o `paybacktime2.exe` en Windows)
aparece el menú. Se navega con **↑ ↓** y se entra con **Enter**:

| Opción | Qué hace |
|---|---|
| **PaybackTime** | empezar una batalla |
| **Headquarters** | cuartel general: crear y administrar equipos, contratar soldados, comprar equipo |
| **Weaponry Tomorrow Ltd.** | editor de armas: cambia las estadísticas de las armas del juego |
| **Sunset Medi & Armor Co.** | editor de objetos y armaduras |
| **MDC-Construction Inc.** | editor de mapas |
| **Project Credits** | créditos del juego original y, al presionar una tecla, los créditos de este port |

**Esc** sale del juego. Para jugar solo se necesitan **Headquarters** y
**PaybackTime**; las otras tres opciones son editores que los autores dejaron
para modificar el juego. Ojo: en los editores, **S** guarda los cambios sobre
los datos del juego.

## 3. Cuartel general: equipos, soldados y compras

El juego ya trae cinco equipos de ejemplo (*Annihilators*, *Machines of Hate*,
*The Renegades*, *Hipun Poppoo* y *Gigamurder Inc.*), así que se puede ir
directo a una batalla. Si quieres tu propio equipo, se hace aquí.

En la pantalla principal del cuartel se mueve con **↑ ↓**, se elige con
**Enter** y se regresa con **Esc**:

- **Create unit**: crea un equipo nuevo. Pide el nombre (escríbelo y presiona
  Enter).
- **Update unit**: administra un equipo existente (ver abajo).
- **Remove unit**: borra un equipo (pide confirmación con **Y**).

A la derecha se ven los créditos, soldados, victorias, derrotas y reputación
del equipo seleccionado.

> El equipo *Annihilators* viene sin soldados. Si lo eliges en una batalla, el
> juego dice *"No warriors in this unit"*: no es un error del port, así venía
> en los datos originales.

### Update unit

| Opción | Qué hace |
|---|---|
| **Update warrior** | entra a un soldado: equiparlo, entrenarlo o curarlo |
| **Hire warrior** | contratar soldados nuevos |
| **Dismiss warrior** | despedir a un soldado |
| **Storages** | almacén del equipo: comprar y vender armas, cargadores y objetos |

**Contratar (Hire warrior):** el juego genera un candidato al azar y muestra
sus atributos. Cada candidato que aparece **cuesta 3000 créditos**. Respondes
**Y** para aceptarlo (y luego le escribes un nombre) o **N** para generar
otro, lo que vuelve a costar 3000. Por eso el manual recomienda no ser muy
exigente: aceptar a uno regular sale más barato que buscar al perfecto.

**Almacén (Storages):**

1. Con **← →** eliges la pestaña: **Weapons** (armas), **Clips** (cargadores)
   u **Others** (armaduras, botiquines, bengalas, granadas...).
2. **Enter** entra a la lista.
3. **↑ ↓** recorren la lista y **RePág / AvPág** cambian de página.
4. **→ compra** una unidad y **← vende** una (se recupera la mitad del precio).
5. **Esc** regresa a las pestañas. Ahí, **U** deshace todas las compras y
   ventas que hiciste desde que entraste al almacén.

**Equipar a un soldado (Update warrior → Choose Equipment):** misma pantalla
que el almacén, pero **→ le da** el objeto al soldado y **← lo regresa** al
almacén. Si el soldado carga demasiado, aparece *"Too heavy !"*.

- **Train Warrior**: gasta los puntos de experiencia (skill points) del
  soldado para subir sus atributos.
- **Heal Warrior**: cura a un soldado herido en batallas anteriores.

Al salir del cuartel pregunta *"Save before quitting? (Y/N)"*: responde **Y**
para no perder los cambios.

## 4. Preparar una batalla

Desde el menú principal, **PaybackTime**:

1. **Battle Options**
   - *Enemy reports* (**← →**): si está en *On*, al empezar tu turno tus
     soldados te avisan dónde vieron enemigos durante el turno del rival.
   - *Ambient light* (**← →**, de 0 a 10): luz general del mapa. Con 0 está
     totalmente oscuro salvo por las lámparas del mapa; con 10 se ve todo.
   - Modo de juego (elige uno con **↑ ↓** y **Enter**):
     - **Classic**: ves todo el mapa todo el tiempo. El más fácil para empezar.
     - **Realistic**: solo ves las partes del mapa que tus soldados ya
       exploraron.
     - **Extreme-Reality**: solo ves lo que tus soldados ven en este momento.
2. **Mapa**: **↑ ↓** para elegir, con vista previa a la derecha; **Enter**
   para aceptar.
3. **Jugadores**: hay un cuadro por color y cada uno tiene seis opciones:
   nadie, humano o CPU en cuatro dificultades (*Ridiculous*, *Easy*,
   *Average* y *Challenging*, de menor a mayor). Por defecto Blue y Red son
   humanos y Green y Yellow no juegan.
   - **↑ ↓** recorren las opciones de un cuadro y **← →** saltan al cuadro de
     al lado. **Enter** elige la opción marcada.
   - **Espacio** sirve para formar alianzas entre colores.
   - Tiene que haber al menos dos participantes.
   - Para continuar, mueve el cursor fuera de los cuadros (subiendo desde la
     primera opción o bajando desde la última) y presiona **Enter**.

   Para jugar contra la computadora, deja Blue como humano y pon a Red como
   CPU. Según el manual, ni siquiera *Ridiculous* es fácil con un equipo
   nuevo, así que para aprender conviene empezar ahí.
4. **Equipo de cada jugador**: eliges uno de la lista con **↑ ↓** y
   **Enter**. Dos jugadores no pueden usar el mismo equipo.
5. **"Blue, choose your warriors"**: eliges qué soldados van a la batalla.
   - **↑ ↓** recorren la lista (**← →** cambian de columna si hay más de 10).
   - **Enter marca** al soldado (su nombre se resalta en el color del equipo).
     Enter otra vez lo desmarca.
   - **Esc confirma** la selección. Necesitas al menos un soldado marcado; si
     no, Esc no hace nada. El máximo es 20.

## 5. Desplegar a los soldados

Antes de empezar, cada jugador humano coloca a sus soldados. Aparece
*"Blue will deploy now. Press enter to deploy."*: presiona **Enter**.

Luego, **para cada soldado** (abajo se ve su nombre y su arma):

1. **Posición** (*"Choose your starting position"*): mueve el cursor con las
   **flechas** y presiona **Enter**. Solo se puede colocar dentro de la **zona
   de despliegue** de tu equipo (marcada en tu color) y en una casilla libre.
   Si Enter no hace nada, el cursor está fuera de la zona o en una casilla
   ocupada.
2. **Orientación** (*"Choose your facing"*): presiona la **flecha** hacia
   donde quieres que mire el soldado y luego **Enter**. Tienes que elegir una
   dirección antes de confirmar.

La CPU despliega sola. Cuando todos terminan aparece *"It's your turn, blue"*;
presiona **Enter** y empieza la batalla.

> Como el mapa es isométrico, las flechas mueven el cursor en diagonal en la
> pantalla. Al principio cuesta un poco; prueba cada flecha para ver hacia
> dónde va.

## 6. La batalla

### La pantalla

- **Mapa** (arriba a la izquierda): el soldado activo tiene una marca encima.
- **Mensajes** (debajo del mapa).
- **Nombre y salud** del soldado activo (abajo).
- **MPS**: puntos de movimiento que le quedan al soldado activo.
- **TURN**: número de turno.
- **GUARDING**: si el soldado está en modo guardia.
- **Menú de acciones** (a la derecha): todas las acciones también se pueden
  hacer desde aquí con **RePág / AvPág** para elegir y **Retroceso
  (Backspace)** para ejecutar. Es útil mientras aprendes las teclas.

### Moverse

| Tecla | Acción |
|---|---|
| **↑** | avanzar una casilla hacia donde mira el soldado |
| **↓** | retroceder una casilla |
| **← →** | girar a la izquierda / derecha (también cuesta MPs) |
| **N** | pasar al siguiente soldado |
| **C** | centrar la vista en el soldado activo |

Cuando un soldado no tiene MPs suficientes para una acción, el contador de MPS
parpadea.

### Acciones

| Tecla | Acción |
|---|---|
| **Enter** | disparar (ver la sección 7) |
| **M** | atacar cuerpo a cuerpo |
| **T** | lanzar el objeto que tiene en la mano (por ejemplo, una granada) o poner una trampa en una puerta |
| **Espacio** | abrir o cerrar la puerta de enfrente |
| **P** | recoger un objeto o revisar un cajón o una puerta (busca objetos y trampas) |
| **A** | dar primeros auxilios (necesita un botiquín en la mano) |
| **G** | activar o desactivar el modo guardia |

**Modo guardia:** si el soldado termina su turno en guardia y le sobran MPs,
puede disparar automáticamente a un enemigo que aparezca en su campo de visión
durante el turno del rival. Que lo note o no depende de su atributo RE. Es la
forma principal de proteger a tu equipo cuando no es tu turno.

### Información

| Tecla | Acción |
|---|---|
| **I** | inventario: cambiar armas y objetos de mano |
| **H** | salud: daño en cada parte del cuerpo (cabeza, pecho, brazos, piernas) |
| **S** | estadísticas del soldado |
| **W** | arma(s) que tiene en la mano |
| **V** | ver el mapa completo |
| **F** | modo de desplazamiento libre: las flechas mueven la cámara en lugar del soldado. **F** o **Esc** para salir |
| **L** | luz de ayuda: ilumina alrededor solo para que tú veas en la oscuridad; no afecta la visión de los soldados ni los disparos |
| **F1** | pantalla de ayuda con las teclas |
| **F2** | modo rápido (animaciones más cortas) |
| **E** | activar o desactivar efectos de sonido |

### Terminar el turno

- **Esc** y luego **Y** terminan tu turno. Después juega el siguiente equipo:
  si es humano, le pasas el teclado; si es la CPU, juega sola (aparecen
  mensajes como *"Searching, seeking..."*).
- **Q** y luego **F10** abandonan la batalla.

## 7. Disparar

1. Con el arma en la mano, presiona **Enter**. Aparece un cursor de objetivo.
2. Muévelo con las **flechas**, o presiona **Espacio** para saltar
   directamente al siguiente enemigo visible.
3. Junto al cursor se ven la **probabilidad de acertar** (un `-` significa que
   no hay línea de visión) y si en esa casilla hay un **-ENEMY-** o un
   **-FRIENDLY-** (aliado: ¡cuidado!).
4. **Enter** confirma el objetivo; **Esc** cancela.
5. El juego pregunta *"Do you want to aim?"*:
   - **A** para apuntar a una parte del cuerpo: **1** cabeza, **2** pecho,
     **3** brazo derecho, **4** brazo izquierdo, **5** pierna derecha, **6**
     pierna izquierda. Apuntar cuesta el doble de MPs y baja la probabilidad de
     acertar (sobre todo a la cabeza), pero el daño va a donde tú quieres.
   - **Esc** para disparar sin apuntar.

Las **armas de energía** permiten elegir cuántas ráfagas disparar (**← →**):
el daño se multiplica por el número de ráfagas, y cada ráfaga gasta una carga
del cargador.

Los **explosivos** dañan las seis partes del cuerpo a la vez y pueden destruir
paredes. Por eso son de lo más efectivo del juego, incluso contra soldados con
buena armadura.

## 8. Después de la batalla

Al terminar aparece una pantalla de estadísticas que compara a los equipos:
sobrevivientes, muertos, disparos, precisión, daño causado, daño que atravesó
las armaduras, sangre perdida, MPs usados, objetos encontrados, explosivos
activados, experiencia y dinero ganado.

- El equipo ganador recibe **40 000 créditos**, más **10 000 por cada enemigo**
  eliminado, y se queda con el equipo que quedó en el campo.
- Los soldados que sobreviven ganan experiencia (**skill points**) para subir
  sus atributos en el cuartel (**Train Warrior**).
- Conviene ir al cuartel después de cada batalla para curar a los heridos
  (**Heal Warrior**) y gastar la experiencia.

## 9. Consejos

Estos vienen del manual original y de lo que nos funcionó probando el port:

- **Compra armaduras antes que armas.** Un soldado sin armadura casi siempre
  muere con dos impactos; con armadura aguanta al menos tres.
- **Lleva botiquines.** Las heridas sangran y un soldado puede morir
  desangrado aunque nadie le vuelva a disparar.
- **Mantén al equipo junto** y que los soldados se cubran entre sí. Un
  soldado solo termina rodeado.
- **Usa el modo guardia** al final de tu turno con los soldados que aún
  tienen MPs.
- **Las granadas lo resuelven casi todo**: antes de entrar a un cuarto con
  enemigos, lanza una granada.
- **Contra la CPU no pelees de frente**: atráela a un cuarto y usa
  explosivos, o pon trampas en las puertas por donde va a pasar.
- **Las bengalas son baratas** y en mapas oscuros cambian todo.

## 10. Referencia rápida de teclas

### Menús y preparación

| Tecla | Acción |
|---|---|
| ↑ ↓ ← → | moverse por las opciones |
| Enter | aceptar / marcar soldado |
| Esc | regresar / confirmar la selección de soldados |
| Y / N | responder preguntas |

### Batalla

| Tecla | Acción | Tecla | Acción |
|---|---|---|---|
| ↑ / ↓ | avanzar / retroceder | ← / → | girar |
| Enter | disparar | M | cuerpo a cuerpo |
| T | lanzar / poner trampa | Espacio | abrir/cerrar puerta |
| P | recoger / revisar | A | primeros auxilios |
| G | modo guardia | N | siguiente soldado |
| I | inventario | H | salud |
| S | estadísticas | W | armas en mano |
| V | mapa | F | cámara libre |
| L | luz de ayuda | C | centrar vista |
| F1 | ayuda | F2 | modo rápido |
| E | efectos de sonido | Impr Pant | captura de pantalla |
| RePág / AvPág | elegir en el menú | Retroceso | ejecutar opción del menú |
| Esc + Y | terminar turno | Q + F10 | abandonar batalla |
