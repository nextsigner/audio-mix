# audio-mix

App QML para [Runik](https://github.com/nextsigner/runik) para armar demos de canciones: una **pista**
fija arriba y, abajo, los **clips** de voz que se van grabando, apilados como en Audacity. Los proyectos se
guardan en el celular y en la PC.

## Qué hace falta

- **Plugin** [runik-audio-record-plugin](https://github.com/nextsigner/runik-audio-record-plugin)
  **1.1.0** o más nuevo, compilado y subido. audio-mix lo descarga solo. Si Runik ya tenía abierta la
  versión anterior, hay que cerrarlo y volver a abrirlo.
- **En la PC**, [wsrun](https://github.com/nextsigner/wsrun) **1.4** o más nuevo (se actualiza solo).
  La clave y la IP se toman de wsrungui si ya estaban cargadas ahí; si no, se ponen en ☰ → Ajustes.

## Ícono en el escritorio

Cada vez que se abre, audio-mix revisa si su ícono (**logo.png**) está en la pantalla de inicio de
Android. Si no está, porque nunca se creó o porque se borró, Android pide agregarlo. El ícono abre Runik
actualizando audio-mix desde GitHub. Probá Runik bajando el APK de
[Releases](https://github.com/nextsigner/runik/releases).

## Uso

1. **☰ → Nuevo proyecto**, y un nombre.
2. En **Audios** (arriba, al lado de Guardar) están los de la PC y los del celular. Los de la PC se bajan con **⬇ Bajar al celular**.
   Después, **Usar de pista** o **Poner de clip** (el clip queda donde está el marcador).
   **▶ Escuchar** lo reproduce antes de decidir, con pausa (también con **Espacio**) y saltos de 10 segundos; si
   está solo en la PC, primero lo baja.
   Para sumar a la PC un audio que está en las descargas del celular: **⬆ Subir uno de Descargas**. Queda en
   la lista de la PC, listo para usar de pista. Se trabaja con archivos **mp3, wav y ogg**. Para los
   ogg hacen falta el plugin de audio **1.13.0** y wsrun **1.8**.
3. Mover el **marcador** tocando la regla o una pista, o con -5 s y +5 s.
4. **Grabar** (el círculo rojo, o **Ctrl + G**): suena la pista desde el marcador y se graba un clip. Con el cuadrado rojo (o **Ctrl + G** otra vez), el clip aparece
   abajo, en esa misma posición, y el marcador vuelve ahí para escucharla.
5. Tocar un audio lo **elige**, y la app dice su nombre. Para **sincronizar** un clip elegido se la arrastra con
   el dedo o se la corre con las flechas del teclado (de a 500 ms; con **Shift**, 100, y con **Ctrl**, 20). Después de moverla, el marcador se pone un poco antes de
   donde empieza y suena todo: el cuadro de **ms** de abajo (Escuchar desde antes) dice cuánto antes (de 50 a 1000 ms; al
   principio 500). Queda guardado para todos los proyectos. Abajo está también el **volumen** del elegido.
6. **Guardar** manda el proyecto a la PC: la pista, los clips y la posición de cada una. Queda en
   amarillo cuando hay cambios sin mandar.
7. **Crear track**, en la fila de abajo con ⏮, -5 s, ▶, grabar y +5 s, une todas las pistas en un solo **mp3** (192 kbps, en `mezclas/`). Antes
   pide el **nombre del archivo** y los datos del mp3: **nombre de la pista, autor, número de track, álbum,
   género y comentarios**. El autor, el álbum y el género se recuerdan para la próxima canción; lo demás queda en
   el proyecto. Si ya hay un archivo con ese nombre, pregunta antes de reemplazarlo. Avisa cuando está y ofrece
   **Compartir**. Hace falta el plugin de audio **1.7.0**.
   **☰ → Exportar la demo** hace lo mismo en WAV.

El **engranaje ⚙** de cada audio, arriba a la derecha, abre sus opciones (a media opacidad, el audio está callado): callarlo, volumen, subirlo o bajarlo
de lugar (la pista queda siempre arriba), **cambiarle el nombre**, **mostrarlo sin gráfica** (un rectángulo liso
y angosto: rojo para la pista y de otro color para cada clip) y eliminarlo del proyecto. El nombre puesto a mano
queda fijo, también al cambiar el audio de la pista; si se lo deja vacío, vuelve el automático.

### En Runik Linux: el celular por USB y wsrun

- **Audios → Descargas del celular** muestra los mp3, wav y ogg de la carpeta Descargas (y sus subcarpetas) de un
  celular enchufado por USB con la **Depuración USB** activada. **Escuchar**, **Usar de pista** y **Poner de clip**
  lo copian a la PC; en el celular no se cambia nada.
- Al terminar **Crear track** o **Exportar la demo**, en vez de Compartir ofrece **Enviar a wsrun**, para
  escucharlo en wsrungui (hace falta wsrun **1.9**), y **Guardar en Descargas del celular**, si está enchufado.
  Ninguno de los dos reemplaza un archivo que ya exista: si el nombre está usado, le agrega un número.

### Salir

**☰ → Salir de audio-mix**, o **Escape**: cierra lo que esté abierto, de a un paso (si está grabando, primero deja de
grabar), y al final pregunta si cerrar audio-mix y volver a Runik.

### Voz en Runik Linux

audio-mix dice en voz alta los avisos, las preguntas, las pantallas y el botón donde queda quieto el mouse (mientras
suena la música, los botones no). Nunca habla mientras graba. Se apaga en **☰ → Voz**.

### Candado

Cada audio tiene un **candado** chico arriba a la derecha de su rectángulo. Abierto (blanco), el audio se puede
correr. Cerrado (amarillo), no se corre ni arrastrándolo ni con las flechas. Se cambia tocándolo, o con **Ctrl + B**
para el audio elegido, y la app dice en voz alta cómo quedó. Se guarda en el proyecto y **Ctrl + Z** también lo
deshace. Bloqueado, todo lo demás sigue funcionando: volumen, efectos, cortes, unir, eliminar. Un clip duplicado
empieza desbloqueado. Arrastrar sobre un clip bloqueado desplaza toda la canción.

### Unir clips

En las opciones de un clip (⚙), **⤒ Unir arriba** y **⤓ Unir abajo** lo juntan con el clip de arriba o el de
abajo en un solo audio, cada parte en su lugar y con su volumen, sus efectos y sus cortes. El audio unido
reemplaza al otro clip (con su nombre y su color). Antes pregunta qué hacer con el clip que se movió:
**Unir y borrar** o **Unir y conservar**. Hace falta el plugin de audio **1.9.0**.

### Ritmo

En las opciones (⚙) de la **pista** y de cada **clip**, **Ritmo** cambia la velocidad de **−50** a **50**, sin cambiar
el tono: **0** es la normal, 50 una vez y media (dura 2/3) y −50 la mitad (dura el doble). Los botones **−10**, **−1**,
**+1** y **+10** la cambian y **0** vuelve a la normal. Al dejar de tocar, la app dice el valor, prepara el audio
(arriba dice *Aplicando efectos…*; una canción entera puede tardar) y lo hace sonar. El audio sigue empezando en el
mismo momento, y los demás no cambian: si se cambia la pista, hay que ajustar también los clips ya grabados. No cambia
el archivo, y **Ctrl + Z** lo deshace. Hace falta el plugin de audio **1.14.0**.

### Efectos de los clips

En las opciones de un clip (⚙) hay efectos pensados para canciones, cada uno con **No** y niveles del
**1** (suave) al **5** (fuerte). Al cambiar uno, suena el clip para escuchar cómo quedó. Se aplican en este orden:

- **Cancelación de ruido**: reconoce el ruido parejo (ventilador, soplido, zumbido) y lo baja también mientras
  se canta. Conviene que la grabación tenga alguna pausa, aunque sea corta: de ahí saca cómo es el ruido.
- **Puerta de ruido**: calla el ruido de fondo y las respiraciones entre frases.
- **Afinación**: lleva cada nota a la más cercana de las 12. Del 1, que corrige apenas y despacio (natural), al
  5, que la clava al instante: el efecto robótico de las canciones actuales.
- **Ecualización general**: saca los graves que embarran y suma presencia y aire, para que la voz se entienda. El
  nivel 3 es lo que antes era el 5; el 4 y el 5 son más intensos. Los proyectos de antes se pasan solos a los
  niveles nuevos (el 5 queda en 3), para que suenen parecido.
- **Ecualizador: graves, medios y agudos**: tres controles separados. Cada nivel suma 3 dB: el 5, 15 dB.
- **Quita eses**: baja las «s» y «ch» que silban.
- **Compresión**: empareja lo fuerte y lo suave, para que la voz se oiga pareja sobre la pista.
- **Doblar la voz**: suma dos copias apenas corridas, una a cada lado: voz más gruesa y en estéreo.
- **Coros**: suma de 2 a 6 voces más, repartidas a los costados.
- **Flanger**: el barrido «de avión».
- **Eco**: repeticiones que se van apagando, de una corta (1) a largas y muchas (5).
- **Reverberación**: ambiente, de una pieza chica (1) a una sala grande (5). La voz pasa a sonar en estéreo.

- **Ambiente**: el lugar o el aparato por donde suena la voz. Se elige uno y cuánto se nota: **Baño**, **Catedral**,
  **Estadio**, **Túnel**, **Teléfono**, **Radio vieja** (con su soplido), **Bajo el agua** y **Otra habitación**. El eco
  y la reverberación agregan espacio sin cambiar la voz; el ambiente además le da el color del lugar.

El botón **🎧 Escuchando**, fijo arriba de las opciones, elige si al probar se oye **solo este** audio o **todo**.
Queda guardado, y al cerrar las opciones siempre vuelve a sonar todo.

No cambian el archivo grabado: se guardan en el proyecto y se aplican también al **Crear track**. Hace falta
el plugin de audio **1.12.0** (con el 1.11.0 no están los ambientes; con el 1.6.0 no están la cancelación de ruido, el ecualizador de graves, medios y
agudos, los coros, el flanger ni el eco, y la ecualización general llega hasta el 3).

Con la pantalla apaisada, los textos y los botones son la mitad de grandes que en vertical.

### Teclado

| Teclas | Qué hacen |
|---|---|
| **Escape** | Vuelve un paso atrás; al final pregunta si salir de audio-mix |
| **Espacio** | Reproducir y pausar, en cualquier pantalla (salvo al escribir en un campo) |
| **←** **→** | Corren 500 ms el audio elegido, sea la pista o un clip |
| **Shift + ←** **→** | Lo corren 100 ms |
| **Ctrl + ←** **→** | Ajuste fino: lo corren 20 ms |
| **Ctrl + 0** | Lleva el audio elegido, sea la pista o un clip, al comienzo (0 ms) |
| **Ctrl + 1** | Lo lleva a donde está el cabezal caliente o, si no está puesto, al marcador |
| **Ctrl + B** | Bloquea o desbloquea el audio elegido, sea la pista o un clip, y lo dice. Bloqueado no se puede correr |
| **Ctrl + Shift + ←** **→** | Mueven el marcador medio segundo |
| **Ctrl + Tab + ←** **→** | Borran el audio elegido desde el marcador hacia ese lado. Antes pregunta: **Enter** sí, **Escape** no |
| **Tab** | Cambia qué desplazan las flechas de los costados: el cabezal, el cabezal caliente o el audio elegido (ver abajo) |
| **Ctrl + S** | Pasa a la salida de audio siguiente (auriculares, parlante del celular, Bluetooth…) y la dice. Queda guardada. Mientras graba, vale para después. Hace falta el plugin de audio **1.3.0** |
| **↑** **↓** | Eligen el audio de arriba o el de abajo, de a uno |
| **Ctrl + ↑** **↓** | Otra canción para la pista (ver abajo) |
| **Suprimir** | Elimina el clip elegido. Antes pregunta |
| **↑ ↓ ← →** en una pregunta | Marcan otro botón (se dice cuál); **Enter** aprieta el marcado y **Escape** es No |
| **Ctrl + Z** | Deshace el último cambio, de a uno: un clip grabado, uno borrado (vuelve), un movimiento, un corte, una unión, el volumen, un efecto, un nombre… Un arrastre cuenta como un solo paso. Guarda hasta 100 |
| **Ctrl + Y** | Rehace lo deshecho con Ctrl + Z. Si después de deshacer se hace otro cambio, ya no se puede rehacer |
| **Ctrl + D** | Duplica el clip elegido justo debajo, en el mismo momento y con el mismo volumen, efectos y cortes. También está en las opciones del clip |
| **Ctrl + G** | Graba un clip desde el marcador, o deja de grabar |
| **Ctrl + A** | Cambia entre la GUI **simple** y la **avanzada** (queda guardado). La avanzada muestra además el cuadro de **ms** y el monitor de la voz 🎧 |
| **Ctrl + C** | Captura toda la pantalla de audio-mix y pregunta si compartir la imagen (WhatsApp, Drive…) |

Con el **mouse**: **clic derecho** sobre un audio lo reproduce desde su comienzo, y **Ctrl + clic** pone o saca el
**cabezal caliente** (ver abajo). **Ctrl + rueda** en cualquier lugar del escenario (pistas, clips, regla o el espacio vacío) acerca o aleja (el momento
que está bajo el mouse queda en su lugar), y **Ctrl + botón derecho** apretado y arrastrando corre todo el
escenario hacia los costados.

Después de correr un audio suena todo desde un poco antes de donde empieza, según el cuadro de **ms** de abajo.
Con **Ctrl + 0** y **Ctrl + 1** no: solo se ubica y el marcador queda donde estaba.

Borrar una parte no cambia el archivo: en las opciones del audio (⚙) está **Recuperar lo borrado**, y también
**✂ Izquierda** y **✂ Derecha** para cortar sin teclado. Hace falta el plugin de audio **1.2.0**.

**↑** y **↓** eligen de a un audio por vez, la pista arriba de todo y los clips debajo, y dicen su nombre. Sin
nada elegido, **↓** elige la pista y **↑** el último clip.

**Ctrl + ↑** y **Ctrl + ↓** cambian la canción de la pista por otra de los audios mp3, wav y ogg de la carpeta
`audio-mix/pistas` de wsrun, en orden alfabético. Al frenar en una, se baja (solo la primera vez) y queda
puesta, con el mismo volumen; si estaba sonando, sigue sonando. Los clips no se tocan. Hace falta wsrun
**1.6** o más nuevo.

**−**, **Todo** y **+** cambian el zoom. Arrastrar una pista desplaza la canción.

### Tab: desplazar el cabezal o el audio

**← →** (500 ms), **Shift + ← →** (100 ms) y **Ctrl + ← →** (20 ms) desplazan al principio el audio elegido. Cada
toque de **Tab** pasa al siguiente y lo dice en voz alta:

1. **Desplazar cabezal**: el marcador amarillo.
2. **Desplazar cabezal caliente**: la línea roja, solo si está puesta. Si no, se saltea.
3. **Desplazar clip** o **Desplazar pista**: el último audio elegido.

Lo que se va a desplazar muestra una flecha a cada costado, y el cabezal, además, se ve el doble de ancho. Un audio
bloqueado no muestra las flechas. Al elegir otro audio, o al grabar o duplicar un clip,
las flechas vuelven a mover el audio. Si se saca el cabezal caliente mientras se lo desplaza, pasan al cabezal común.

## Cabezal caliente

**Ctrl + clic** en cualquier lugar del escenario pone una **línea roja**, el cabezal caliente. Otro **Ctrl + clic**
lo saca. Mientras está, **▶** y **grabar** (también **Ctrl + G**) empiezan siempre desde ahí y no desde el
marcador común; así se puede repetir una toma desde el mismo lugar las veces que haga falta. Sin cabezal
caliente, todo empieza donde está el marcador, como siempre.

## Modo simple y avanzado

El botón de arriba a la derecha, siempre a la vista, cambia entre los dos (lo mismo que **Ctrl + A**): **Más**
pasa al avanzado y **Menos** al simple. El avanzado suma el cuadro de ms, el monitor de la voz y el micrófono.

## Micrófono

audio-mix graba y monitorea con el **micrófono del celular**, aunque haya un auricular o un adaptador USB-C a
jack conectado: Android suele tomar el micrófono del adaptador, que muchas veces no entrega ningún sonido. Para
usar otro, en el modo avanzado está **🎤 Micrófono**, con los que haya conectados; queda guardado. Si el elegido no
está conectado, se usa el del celular. Si Android abre otro igual, la app lo avisa. Los de auriculares Bluetooth
no aparecen, porque Android los usa en modo llamada y la música sonaría como por teléfono. Hace falta el plugin de
audio **1.10.0**.

### En Runik Linux: el micrófono del celular por USB

Si la PC no tiene micrófono, o la entrada está rota, se puede cantar en el **celular enchufado por USB**: la pista suena
en la PC y la voz entra por el celular. No hace falta abrir nada en el celular. La voz la manda
[scrcpy](https://github.com/Genymobile/scrcpy), sin comprimir.

1. En el celular (Android 11 o más nuevo; en el 11, con la pantalla desbloqueada): **Opciones de desarrollador → Depuración USB**.
2. Enchufarlo a la PC. En audio-mix, modo avanzado: **🎤 Micrófono → Celular por USB**.
3. La primera vez, el celular pregunta si permite la depuración USB: aceptar, y marcar *Permitir siempre*.
4. **Grabar**. La primera toma tarda unos segundos en empezar, mientras se conecta; las siguientes, no. Volver a tocar
   Grabar mientras se conecta lo cancela.

Sin elegir nada, si hay un celular enchufado con la depuración USB se usa ese. Si todos los clips quedan corridos lo
mismo, se corrige con los milisegundos de **☰ → Ajustes**. Hacen falta el plugin de audio **1.15.0** y, en el
sistema, los paquetes `scrcpy` y `android-tools`.

## Monitor de la voz

**🎧 Monitor de la voz** hace que lo que entra por el micrófono salga por los auriculares, también mientras
suena la pista y mientras se graba. Al prenderlo aparecen **−** y **+** para su volumen (queda guardado) y una
barra con lo que entra. En la GUI avanzada (**Ctrl + A**), el cuadro de **ms**, el volumen del audio elegido (🔊) y el botón 🎧 van en
una sola fila. En la simple no aparecen el cuadro de ms ni el monitor (al pasar a la simple se apaga). Conviene usarlo con **auriculares**: con el parlante, acopla. Con Bluetooth la voz llega
tarde, y eso molesta para cantar. Al salir de la app se apaga. Hace falta el plugin de audio **1.8.0**.

## Sincronización

Todas las pistas salen de un solo mezclador en C++: no se corren entre sí. Al grabar, el plugin mide lo
que tarda el celular en sacar y en tomar el sonido, y lo descuenta de la voz.

- Conviene usar **auriculares con cable**: con el parlante, la pista se mete en el micrófono.
- Con auriculares **Bluetooth** el retraso puede no medirse bien. Si todos los clips quedan atrasados lo
  mismo, cargar esos milisegundos en ☰ → Ajustes y las nuevas salen corregidas.
- Runik tiene que quedar a la vista mientras graba.

## Conexión

audio-mix usa el servidor HTTP de wsrun (puerto 8766), con cada pedido firmado con la clave. Prueba a la
vez la IP de la red de casa y la dirección de ngrok, y usa la que contesta. Para usarlo **desde
internet**, ngrok tiene que apuntar al puerto 8766 en lugar del 8770: wsrun pasa los juegos a jsonwss
(ver el README de wsrun).

## Archivos

En el celular, en `Documents/audio-mix`:

- `proyectos/<nombre>/`: `proyecto.json`, la pista y los clips (WAV). Se guarda solo con cada cambio.
- `audios/`: lo bajado de la PC.
- `pistas/`: las pistas bajadas al pasar con las flechas.
- `mezclas/`: las demos exportadas.
- `capturas/`: las capturas de pantalla hechas con **Ctrl + C**.

En la PC, en `wsrun/proyectos/<nombre>/`, con los mismos archivos.

```json
{
  "app": "audio-mix", "version": 1, "nombre": "Mi canción",
  "pista": { "archivo": "tema.mp3", "titulo": "tema", "inicio": 0, "volumen": 1, "callada": false },
  "voces": [
    { "archivo": "voz_2026-12-17_22-40-00_15.wav", "titulo": "Voz 1", "inicio": 82000, "volumen": 1, "callada": false, "sinGrafica": false,
      "tinte": "#4da6ff", "origen": "Voz 1.wav", "nombreFijo": false, "corte": 0, "largo": 0,
      "eqEscala": 2, "ruido": 2, "puerta": 1, "afinacion": 2, "eq": 3, "graves": 0, "medios": 1, "agudos": 2,
      "eses": 2, "comp": 2, "doble": 0, "coros": 0, "flanger": 0, "eco": 1, "reverb": 2,
      "ambiente": 0, "lugar": "catedral" }
  ]
}
```

`inicio`, `corte` (lo borrado al comienzo) y `largo` (lo que suena; 0 = hasta el final) están en milisegundos. Sacar un clip del proyecto no borra su archivo.

Código: `main.qml` (arranque; si algo falla muestra el error), `AudioMix.qml` (la app), `Servidor.qml`
(conexión con wsrun) y `Onda.qml` (dibujo de la onda).
