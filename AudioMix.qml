import QtQuick
import QtQuick.Controls.Basic
import QtCore
import unik.Unik 1.0

// audio-mix: una pista fija arriba y voces grabadas abajo, como en Audacity.
//
// - El sonido y la grabación los hace el plugin runik-audio-record-plugin (tipo
//   Multipista): todas las pistas salen de un solo mezclador y no se corren.
// - Cada proyecto es una carpeta en Documents/audio-mix/proyectos/<nombre> con
//   proyecto.json, la pista y las voces. Se guarda solo en el celular; el botón
//   Guardar lo manda a la PC (wsrun, ver Servidor.qml).

Item {
    id: r
    anchors.fill: parent

    property real fs: 16
    readonly property bool apaisado: width > height
    property real escala: apaisado ? 0.8 : 1.6      // subir o bajar para agrandar o achicar todo
    readonly property real f: fs * escala
    readonly property real m: f * 0.4
    signal salirConfirmado()

    readonly property color cAmarillo: "#ffe14d"
    readonly property color cVerde: "#3ccf7a"
    readonly property color cPista: "#ff3030"       // la pista sin gráfica, siempre
    // Las voces sin gráfica: ninguno es rojo ni muy oscuro
    readonly property var colores: ["#4da6ff", "#3ccf7a", "#c58cff", "#35e0e0", "#ffb347", "#e3dac9", "#b4e34d", "#ff9ae0"]
    readonly property color cRojo: "#ff6b6b"

    // ---------- Estado ----------
    readonly property string nombrePlugin: "runik-audio-record-plugin"
    property var motor: null            // Multipista
    property var red: null              // Transferencia
    property string avisoPlugin: "Cargando…"
    property string aviso: ""
    property bool avisoMalo: false

    property string proyecto: ""        // nombre del proyecto abierto
    property bool sinMandar: false      // hay cambios que no están en la PC
    property bool mandando: false
    property int elegida: 0             // pid de la voz elegida
    property int indiceElegida: -1
    property int opciones: 0            // pid del audio con el menú de opciones abierto
    property int indiceOpciones: -1
    property int puntoInicio: 0         // donde empezó a sonar: ahí vuelve al terminar

    property real pxMs: 0.03            // píxeles por milisegundo (zoom)
    property real desde: 0              // ms en el borde izquierdo
    readonly property int pos: motor ? motor.posicion : 0
    readonly property bool sonando: motor !== null && motor.reproduciendo
    readonly property bool grabando: motor !== null && motor.grabando
    readonly property bool hayPista: pistas.count > 0 && pistas.get(0).esPista

    property string panel: ""           // "", "proyecto", "nuevo", "abrir", "audios", "subir", "ajustes", "nombre", "track"
    property var pregunta: null         // {texto, boton, si}
    property string mezcla: ""          // última mezcla exportada
    property bool exportando: false

    ListModel { id: pistas }            // pid, esPista, titulo, archivo, inicio, duracion, volumen, callada, leida, sinGrafica,
                                        // bloqueada (candado cerrado: no se puede correr en el tiempo),
                                        // tinte (color sin gráfica), origen (nombre del audio), nombreFijo (puesto a mano),
                                        // corte (ms borrados al comienzo), largo (ms que suenan, 0 = hasta el final), total,
                                        // y los de "efectos" (ruido, puerta, eq, eco…), de 0 a 5, y "lugar" (el del efecto ambiente)

    Settings {
        id: cfg
        category: "runik-audio-mix"
        property string servidor: ""
        property string internet: ""
        property string clave: ""
        property string ultimo: ""
        property int ajuste: 0
        property int retroceso: 500     // ms antes del audio movido desde donde se escucha (50 a 1000)
        // Datos del track que suelen repetirse entre canciones
        property string autor: ""
        property string album: ""
        property string genero: ""
        property string salida: ""         // clave de la salida de audio elegida con Ctrl+S ("" = la normal)
        property string microfono: ""      // clave del micrófono elegido ("" = el del celular)
        property bool avanzado: true       // GUI avanzada (botón de arriba a la derecha o Ctrl+A): ms, monitor y micrófono
        property real volMonitor: 0.8
        property bool voz: true            // Runik Linux: que audio-mix hable
        property bool soloClip: false      // en las opciones de un audio: escuchar solo ese, o todo
    }
    Settings {                          // lo ya cargado en wsrungui sirve también acá (solo se lee)
        id: cfgWsrun
        category: "runik-wsrungui"
        property string servidor: "ws://192.168.1.12:8765"
        property string clave: ""
    }
    readonly property string claveEnUso: cfg.clave !== "" ? cfg.clave : cfgWsrun.clave
    readonly property string servidorEnUso: cfg.servidor !== "" ? cfg.servidor : cfgWsrun.servidor

    Unik { id: u }
    Servidor {
        id: pc
        red: r.red
        local: r.servidorEnUso
        internet: cfg.internet
        clave: r.claveEnUso
    }
    Celular {                           // Runik Linux: Descargas del celular enchufado por USB
        id: usb
        temporal: String(u.getPath(2)) + "/audio-mix-adb.txt"
        preferido: cfg.microfono.indexOf("celular:") === 0 ? cfg.microfono.slice(8) : ""
        bytesDe: ruta => u.fileExist(ruta) && r.red ? r.red.bytes(ruta) : -1
    }

    readonly property string raiz: String(u.getPath(3)) + "/audio-mix"
    readonly property string carpetaAudios: raiz + "/audios"
    function carpetaDe(nombre) { return raiz + "/proyectos/" + nombre }

    // ---------- Avisos ----------
    Timer { id: borrarAviso; interval: 8000; onTriggered: r.aviso = "" }
    function avisar(t, malo) {
        aviso = t
        avisoMalo = malo === true
        if (avisoMalo) console.log("audio-mix: " + t)
        borrarAviso.restart()
        hablar(t)
    }
    // En Runik Linux no hay TalkBack: lo dice la voz del sistema. En Android lo lee TalkBack, si está prendido.
    function hablar(t) {
        if (typeof accesibilidad === "undefined") return
        if (!enLinux) { accesibilidad.anunciar(t); return }
        t = t.replace(/\u2212/g, "menos ").replace(/[\u2190-\u2bff\ufe0f\ud800-\udfff]/g, " ").replace(/^[\s:]+/, "")     // sin los símbolos de los botones
        if (t === "") return
        if (cfg.voz && !grabando && !esperandoMicrofono) accesibilidad.decir(t)      // grabando no: entraría por el micrófono
    }

    // Lo muestra arriba y lo dice en voz alta, aunque TalkBack esté apagado
    function decir(t) {
        aviso = t
        avisoMalo = false
        borrarAviso.restart()
        if (typeof accesibilidad === "undefined" || (enLinux && (!cfg.voz || grabando))) return
        if (typeof accesibilidad.decir === "function") accesibilidad.decir(t); else accesibilidad.anunciar(t)
    }

    // ---------- Plugin ----------
    function cargarPlugin() {
        if (typeof plugins === "undefined") {
            avisoPlugin = "Esta versión de Runik no carga plugins. Hay que instalar la APK nueva."
            return
        }
        if (plugins.cargar(nombrePlugin) && crearMotor()) return
        // No está descargado, o es una versión sin mezclador
        let vieja = plugins.cargado(nombrePlugin)
        avisoPlugin = "Descargando el plugin de audio…"
        plugins.instalado.connect(function (nombre, ok, error) {
            if (nombre !== r.nombrePlugin || r.motor) return
            if (!ok) r.avisoPlugin = "No se pudo cargar el plugin de audio: " + error
            else if (vieja) r.avisoPlugin = "Se descargó el plugin de audio. Si en la PC ya está compilada la versión 1.1.0 o más nueva, cerrá Runik y volvé a abrirlo."
            else if (!r.crearMotor()) r.avisoPlugin = "El plugin de audio es una versión vieja, sin mezclador. Hay que compilarlo en la PC (git pull y sh compilar.sh) y subirlo."
        })
        plugins.instalar(nombrePlugin)
    }
    function crearMotor() {
        let a = null
        try {
            a = Qt.createQmlObject('import runik.AudioRecord; Multipista { }', r, 'motor')
            red = Qt.createQmlObject('import runik.AudioRecord; Transferencia { }', r, 'red')
        } catch (e) {
            console.log("audio-mix: " + e)
            if (a) a.destroy()
            return false
        }
        a.ajuste = cfg.ajuste
        motor = a
        cfg.retroceso = Math.max(50, Math.min(1000, cfg.retroceso))
        salidaGuardada()
        if (hayMicrofonos()) { motor.microfono = cfg.microfono; leerMicrofonos() }
        avisoPlugin = ""
        if (cfg.ultimo !== "" && u.fileExist(carpetaDe(cfg.ultimo) + "/proyecto.json")) abrirProyecto(cfg.ultimo)
        else panel = "nuevo"
        return true
    }
    Connections {
        target: r.motor
        function onUnida(archivo, inicio, ok) { r.unido(ok, inicio) }
        function onProcesada(id, duracion) {
            let i = r.indice(id)
            if (i < 0) return
            pistas.setProperty(i, "total", duracion)
            r.medir(i)
            r.ondas++
            if (r.oirEfecto === id) { r.oirEfecto = 0; r.escuchar(id) }
        }
        function onCargada(id, duracion) {
            let i = r.indice(id)
            if (i < 0) return
            let ritmo = pistas.get(i).ritmo
            // Con otro ritmo, la duración nueva se confirma al terminar de prepararlo (onProcesada)
            pistas.setProperty(i, "total", r.hayRitmo() ? Math.round(duracion / r.factorRitmo(ritmo)) : duracion)
            if (ritmo !== 0 && !r.hayRitmo()) r.actualizarPlugin("1.14.0", "cambiar el ritmo")
            r.medir(i)
            pistas.setProperty(i, "leida", true)
            if (id === r.sonarAlCargar) Qt.callLater(r.seguirSonando)
        }
        function onNoCargada(id, error) {
            let i = r.indice(id)
            if (i < 0) return
            pistas.setProperty(i, "duracion", -1)
            if (id === r.sonarAlCargar) r.sonarAlCargar = 0
            r.avisar("No se pudo cargar " + pistas.get(i).titulo + ": " + error, true)
        }
        function onGrabada(id, archivo, inicio, duracion) {
            let nombre = archivo.slice(archivo.lastIndexOf("/") + 1)
            let titulo = r.tituloVoz()
            pistas.append(Object.assign(r.efectosDe({}), { pid: id, esPista: false, titulo: titulo, archivo: nombre, inicio: inicio,
                            tinte: r.tinteLibre(), origen: titulo + ".wav", nombreFijo: false,
                            corte: 0, largo: 0, total: duracion,
                            duracion: duracion, volumen: 1, callada: false, leida: true, sinGrafica: false, bloqueada: false }))
            r.elegir(id)
            r.cambio()
            lista.positionViewAtEnd()
            r.avisar("Clip guardado en " + r.mmss(inicio))
        }
        function onTerminada() { r.irA(r.puntoInicio) }
        function onFallo(error) { r.avisar(error, true) }
        function onPosicionChanged() { if (r.sonando) r.seguirMarcador() }
        function onExportada(archivo, ok) {
            r.exportando = false
            if (!ok) { r.avisar(r.mezclaMp3 ? "No se pudo crear el track" : "No se pudo exportar la mezcla", true); return }
            r.mezcla = ""               // aunque sea el mismo archivo, hay que enviarlo de nuevo
            r.mezcla = archivo
            r.decir(r.mezclaMp3 ? "Track creado" : "Mezcla guardada")
        }
    }
    onSonandoChanged: {
        if (sonando && oyendo) oido.pausar()
        cuidarPantalla()
    }
    onOyendoChanged: cuidarPantalla()
    function cuidarPantalla() { if (typeof dispositivo !== "undefined") dispositivo.pantallaEncendida = sonando || oyendo }
    Connections {       // Android silencia el micrófono de las apps que no se ven
        target: Qt.application
        function onStateChanged() {
            r.tabApretada = false
            if (Qt.application.state !== Qt.ApplicationSuspended) return
            if (r.sonando) r.motor.detener()
            if (r.oyendo) r.oido.pausar()
            if (r.monitoreando) r.motor.monitor = false
            r.guardarLocal()
        }
    }

    // ---------- Pistas ----------
    function indice(pid) {
        for (let i = 0; i < pistas.count; i++) if (pistas.get(i).pid === pid) return i
        return -1
    }
    function elegir(pid) {
        if (pid !== 0) {
            if (pid !== elegida) objetivo = "audio"     // al elegir otro audio, las flechas lo mueven a él
            ultimaElegida = pid
        }
        elegida = pid
        indiceElegida = indice(pid)
    }
    // La elige quien usa la app: además dice cuál es
    function seleccionar(pid) {
        let antes = elegida
        elegir(pid)
        if (indiceElegida < 0 || antes === pid) return
        let p = pistas.get(indiceElegida)
        decir((p.esPista ? "Pista: " : "") + p.titulo)
    }
    // El color menos usado entre las voces
    function tinteLibre() {
        let usos = colores.map(c => 0)
        for (let i = 0; i < pistas.count; i++) {
            let k = colores.indexOf(pistas.get(i).tinte)
            if (k >= 0 && !pistas.get(i).esPista) usos[k]++
        }
        return colores[usos.indexOf(Math.min.apply(null, usos))]
    }
    function cambiarNombre(i, nombre) {
        if (i < 0 || i >= pistas.count) return
        let p = pistas.get(i)
        nombre = String(nombre).replace(/\s+/g, " ").trim().slice(0, 80)
        let fijo = nombre !== ""            // vacío: vuelve al automático
        if (!fijo) nombre = sinExtension(p.origen)
        pistas.setProperty(i, "nombreFijo", fijo)
        pistas.setProperty(i, "titulo", nombre)
        cambio()
        decir("Nombre: " + nombre)
    }
    function tituloVoz() {
        let n = 0
        for (let i = 0; i < pistas.count; i++) {
            let k = /^(?:Voz|Clip) (\d+)$/.exec(pistas.get(i).titulo)
            if (k) n = Math.max(n, parseInt(k[1]))
        }
        return "Clip " + (n + 1)
    }
    function sinExtension(n) { return String(n).replace(/\.[^.]+$/, "") }
    function limpiarNombre(n) {
        return String(n).replace(/[\/\\:*?"<>|\x00-\x1f]/g, " ").replace(/\s+/g, " ").trim().replace(/^\.+/, "").slice(0, 80).trim()
    }
    function ponerPista(p) {        // p: {esPista, titulo, archivo, inicio, volumen, callada}
        let inicio = Math.round(Number(p.inicio) || 0)
        let vol = p.volumen === undefined ? 1 : Number(p.volumen)
        // "inicio" es donde empieza lo que suena; el mezclador cuenta desde el comienzo del archivo
        let corte = Math.max(0, Math.round(Number(p.corte) || 0)), largo = Math.max(0, Math.round(Number(p.largo) || 0))
        let id = motor.agregar(carpetaDe(proyecto) + "/" + p.archivo, inicio - corte, vol)
        if ((corte > 0 || largo > 0) && puedeCortar()) motor.recortar(id, corte, largo > 0 ? corte + largo : -1)
        if (p.callada) motor.silenciar(id, true)
        let titulo = String(p.titulo || sinExtension(p.archivo))
        let ext = (/\.[^.]+$/.exec(String(p.archivo)) || [""])[0]
        let o = { pid: id, esPista: p.esPista === true, titulo: titulo, archivo: String(p.archivo),
                  tinte: colores.indexOf(p.tinte) >= 0 ? p.tinte : tinteLibre(),
                  origen: String(p.origen || titulo + ext), nombreFijo: p.nombreFijo === true,
                  corte: corte, largo: largo, total: 0,
                  inicio: inicio, duracion: 0, volumen: vol, callada: p.callada === true, leida: false,
                  sinGrafica: p.sinGrafica === true, bloqueada: p.bloqueada === true }
        Object.assign(o, efectosDe(p))
        if ((o.ritmo !== 0 || efectos.some(k => o[k] > 0)) && hayEfectos()) mandarEfectos(id, o)
        if (o.esPista) pistas.insert(0, o); else pistas.append(o)
        return id
    }
    // Copia el audio a la carpeta del proyecto y lo agrega
    function usarAudio(ruta, comoPista) {
        if (proyecto === "") { panel = "nuevo"; return }
        if (grabando || faltaParaOgg(ruta)) return
        let original = ruta.slice(ruta.lastIndexOf("/") + 1)
        let ext = (/\.[^.]+$/.exec(original) || [".mp3"])[0].toLowerCase()
        let base = limpiarNombre(sinExtension(original)) || "audio"
        let nombre = base + ext
        for (let i = 2; u.fileExist(carpetaDe(proyecto) + "/" + nombre); i++) nombre = base + " " + i + ext
        if (!u.cpFile(ruta, carpetaDe(proyecto) + "/" + nombre)) { avisar("No se pudo copiar el audio al proyecto", true); return }
        motor.pausar()
        let fijo = comoPista && hayPista && pistas.get(0).nombreFijo ? pistas.get(0).titulo : ""
        if (comoPista && hayPista) {
            motor.quitar(pistas.get(0).pid)
            pistas.remove(0)
        }
        let id = ponerPista({ esPista: comoPista, titulo: fijo || sinExtension(original), origen: original, nombreFijo: fijo !== "", archivo: nombre, inicio: comoPista ? 0 : pos })
        elegir(comoPista ? 0 : id)
        panel = ""
        cambio()
    }
    function moverA(i, inicio) {
        if (i < 0 || i >= pistas.count) return
        let p = pistas.get(i)
        if (p.bloqueada) return
        inicio = Math.round(Math.max(inicio, 100 - Math.max(100, p.duracion)))
        if (inicio === p.inicio) return
        pistas.setProperty(i, "inicio", inicio)
        motor.mover(p.pid, inicio - p.corte)
        cambio()
    }
    // ---------- Candado ----------
    // Cerrado, el audio no se corre ni arrastrándolo ni con las flechas. Se cambia tocándolo o con Ctrl+B.
    function alternarBloqueo(i) {
        if (grabando) return
        if (i < 0 || i >= pistas.count) { decir("No hay ningún audio elegido"); return }
        let si = !pistas.get(i).bloqueada
        pistas.setProperty(i, "bloqueada", si)
        cambio()
        let p = pistas.get(i)
        decir(p.esPista ? (si ? "Pista bloqueada" : "Pista desbloqueada") : p.titulo + (si ? ", bloqueado" : ", desbloqueado"))
    }
    property real dichoBloqueo: 0       // para no repetirlo con la flecha apretada
    function avisarBloqueo(i) {
        if (Date.now() - dichoBloqueo < 2000) return
        dichoBloqueo = Date.now()
        let p = pistas.get(i)
        decir((p.esPista ? "La pista está bloqueada" : p.titulo + " está bloqueado") + ". Control B para desbloquear")
    }
    // Después de mover un audio suena todo desde un poco antes de donde empieza (cfg.retroceso).
    // Espera un momento, por si se lo mueve varias veces seguidas.
    property int movida: 0
    Timer { id: escucharPronto; interval: 400; onTriggered: r.escucharMovida() }
    function moverYEscuchar(i, inicio) {
        if (grabando || i < 0 || i >= pistas.count) return
        moverA(i, inicio)
        escuchar(pistas.get(i).pid)
    }
    function reproducirDesde(ms) {
        if (!motor || grabando) return
        escucharPronto.stop()
        sonarAlCargar = 0
        irA(ms)
        puntoInicio = motor.posicion
        if (!sonando) motor.reproducir()
    }
    function escuchar(pid) { movida = pid; escucharPronto.restart() }
    function escucharMovida() {
        let i = indice(movida)
        movida = 0
        if (i < 0 || grabando || !motor) return
        sonarAlCargar = 0
        irA(pistas.get(i).inicio - cfg.retroceso)
        puntoInicio = motor.posicion
        if (!sonando) motor.reproducir()
    }
    // ---------- Borrar una parte ----------
    // No toca el archivo: se guarda qué parte suena, y se puede recuperar desde las opciones.
    // ---------- Efectos de voz ----------
    // En el orden en que se aplican
    readonly property var efectos: ["ruido", "puerta", "afinacion", "eq", "graves", "medios", "agudos", "eses", "comp",
                                    "doble", "coros", "flanger", "eco", "reverb", "ambiente"]
    readonly property var nombresEfecto: ({ ruido: "Cancelación de ruido", puerta: "Puerta de ruido", afinacion: "Afinación",
                                            eq: "Ecualización general", graves: "Ecualizador: graves",
                                            medios: "Ecualizador: medios", agudos: "Ecualizador: agudos", eses: "Quita eses",
                                            comp: "Compresión", doble: "Doblar la voz", coros: "Coros", flanger: "Flanger", eco: "Eco",
                                            reverb: "Reverberación", ambiente: "Ambiente" })
    // Dónde o por dónde suena, para el efecto ambiente. Las claves son las del plugin (listaLugares)
    readonly property var lugares: ["bano", "catedral", "estadio", "tunel", "telefono", "radio", "agua", "pared"]
    readonly property var nombresLugar: ({ bano: "Baño", catedral: "Catedral", estadio: "Estadio", tunel: "Túnel", telefono: "Teléfono",
                                           radio: "Radio vieja", agua: "Bajo el agua", pared: "Otra habitación" })
    readonly property var clavesEfectos: efectos.concat(["lugar", "ritmo"])
    function valorEfecto(k, v) {
        if (k === "ritmo") return Math.max(-50, Math.min(50, Math.round(Number(v) || 0)))
        return k === "lugar" ? (lugares.indexOf(v) >= 0 ? v : "catedral") : nivelDe(v)
    }
    readonly property var nuevos: ["afinacion", "eses", "puerta", "doble"]                                  // desde el plugin 1.6.0
    readonly property var nuevos111: ["ruido", "graves", "medios", "agudos", "coros", "flanger", "eco"]     // desde el 1.11.0
    function hay111() { return motor !== null && typeof motor.listaEfectos === "function" }
    function hay112() { return motor !== null && typeof motor.listaLugares === "function" }
    // Niveles de un clip guardado. Hasta el plugin 1.10 la ecualización era más suave: su 5 es el 3 de
    // ahora. Los proyectos de antes (sin eqEscala) se pasan a la escala nueva para que suenen parecido.
    function efectosDe(p) {
        let o = {}
        for (let k of clavesEfectos) o[k] = valorEfecto(k, p[k])
        if (o.eq > 0 && p.eqEscala !== 2) o.eq = Math.max(1, Math.round(o.eq * 3 / 5))
        return o
    }
    function mandarEfectos(pid, p) {
        let m = {}
        for (let k of clavesEfectos) m[k] = p[k]
        if (!hay111()) m.eq = Math.min(5, Math.round(m.eq * 5 / 3))       // plugin viejo: su escala
        if (typeof motor.efectosVoz === "function") motor.efectosVoz(pid, m)
        else motor.efectos(pid, m.reverb, m.eq, m.comp)
    }
    property int oirEfecto: 0           // al terminar de prepararse, se escucha
    function nivelDe(v) { return Math.max(0, Math.min(5, Math.round(Number(v) || 0))) }
    function hayEfectos() { return motor !== null && typeof motor.efectos === "function" }
    function ponerEfecto(i, cual, nivel) {
        if (i < 0 || i >= pistas.count || grabando) return
        if (!hayEfectos()) { actualizarPlugin("1.5.0", "usar efectos"); return }
        if (nuevos.indexOf(cual) >= 0 && typeof motor.efectosVoz !== "function") { actualizarPlugin("1.6.0", "usar " + nombresEfecto[cual].toLowerCase()); return }
        if (nivel > 0 && !hay111() && (nuevos111.indexOf(cual) >= 0 || (cual === "eq" && nivel > 3))) {
            actualizarPlugin("1.11.0", "usar " + nombresEfecto[cual].toLowerCase() + (cual === "eq" ? " " + nivel : ""))
            return
        }
        if (nivel > 0 && cual === "ambiente" && !hay112()) { actualizarPlugin("1.12.0", "usar ambientes"); return }
        pistas.setProperty(i, cual, nivel)
        let p = pistas.get(i)
        mandarEfectos(p.pid, p)
        oirEfecto = p.pid
        cambio()
        decir(nombresEfecto[cual] + (nivel === 0 ? ": no" : " " + nivel))
    }
    // ---------- Ritmo ----------
    // Velocidad de la pista o del clip, de -50 (la mitad) a 50 (una vez y media), sin cambiar el tono.
    // El audio sigue empezando en el mismo momento. Los cortes se guardan en ms del audio ya cambiado:
    // al cambiar el ritmo se ajustan, para que siga sonando la misma parte.
    property int ondas: 0               // sube cuando cambia el sonido de algún audio: se vuelve a dibujar
    property int ritmoPid: 0            // el que falta mandar al mezclador
    property var baseRitmo: null        // de dónde se partió, para no sumar redondeos con muchos toques
    Timer { id: tRitmo; interval: 600; onTriggered: r.mandarRitmo() }       // espera, por si se toca varias veces
    function hayRitmo() { return hay111() && motor.listaEfectos().indexOf("ritmo") >= 0 }
    function factorRitmo(v) { return (100 + v) / 100 }
    function textoRitmo(v) { return v === 0 ? "normal" : (v > 0 ? "más " : "menos ") + Math.abs(v) }
    function ponerRitmo(i, valor) {
        if (i < 0 || i >= pistas.count || grabando) return
        let p = pistas.get(i)
        if (!p.leida) return
        if (!hayRitmo()) { actualizarPlugin("1.14.0", "cambiar el ritmo"); return }
        valor = valorEfecto("ritmo", valor)
        if (valor === p.ritmo) { decir("Ritmo " + textoRitmo(valor)); return }
        if (ritmoPid !== 0 && ritmoPid !== p.pid) mandarRitmo()
        if (sonando) motor.pausar()
        escucharPronto.stop()
        let b = baseRitmo
        if (!b || b.pid !== p.pid || b.ritmoFin !== p.ritmo || b.corteFin !== p.corte || b.largoFin !== p.largo)
            b = { pid: p.pid, ritmo: p.ritmo, corte: p.corte, largo: p.largo }
        let k = factorRitmo(b.ritmo) / factorRitmo(valor)
        let corte = Math.round(b.corte * k), largo = b.largo > 0 ? Math.max(1, Math.round(b.largo * k)) : 0
        let total = Math.round(p.total * factorRitmo(p.ritmo) / factorRitmo(valor))
        pistas.setProperty(i, "ritmo", valor)
        pistas.setProperty(i, "corte", corte)
        pistas.setProperty(i, "largo", largo)
        pistas.setProperty(i, "total", total)
        medir(i)
        baseRitmo = Object.assign({}, b, { ritmoFin: valor, corteFin: corte, largoFin: largo })
        ritmoPid = p.pid
        tRitmo.restart()
        cambio()
    }
    function mandarRitmo() {
        tRitmo.stop()
        let i = indice(ritmoPid)
        ritmoPid = 0
        if (i < 0 || !motor) return
        let p = pistas.get(i)
        motor.recortar(p.pid, p.corte, p.largo > 0 ? p.corte + p.largo : -1)
        motor.mover(p.pid, p.inicio - p.corte)
        oirEfecto = p.pid
        mandarEfectos(p.pid, p)
        if (oirEfecto === p.pid && !(motor.procesando > 0)) { oirEfecto = 0; escuchar(p.pid) }     // volvió al que ya tenía
        decir("Ritmo " + textoRitmo(p.ritmo))
    }
    // Mientras se preparan los efectos, la mezcla todavía no es la que tiene que ser
    function preparando() {
        if (!motor || (ritmoPid === 0 && !(motor.procesando > 0))) return false
        avisar("Esperá a que terminen de aplicarse los efectos", true)
        return true
    }
    // Elegir un lugar con el ambiente apagado lo prende en 3
    function ponerLugar(i, lugar) {
        if (i < 0 || i >= pistas.count || grabando) return
        if (!hay112()) { actualizarPlugin("1.12.0", "usar ambientes"); return }
        pistas.setProperty(i, "lugar", lugar)
        if (pistas.get(i).ambiente === 0) pistas.setProperty(i, "ambiente", 3)
        let p = pistas.get(i)
        mandarEfectos(p.pid, p)
        oirEfecto = p.pid
        cambio()
        decir(nombresLugar[lugar] + " " + p.ambiente)
    }
    function pluginAlMenos(v) {
        let a = String(typeof plugins !== "undefined" && plugins.version ? plugins.version(nombrePlugin) : "").split(".").map(Number)
        let b = v.split(".").map(Number)
        for (let i = 0; i < 3; i++) if ((a[i] || 0) !== b[i]) return (a[i] || 0) > b[i]
        return true
    }
    // Formatos con los que se trabaja. Para leer los .ogg hace falta el plugin 1.13.0
    readonly property var filtroAudios: ["*.mp3", "*.wav", "*.ogg"]
    function faltaParaOgg(ruta) {
        if (!/\.ogg$/i.test(ruta) || motor === null || typeof motor.formatos === "function") return false
        actualizarPlugin("1.13.0", "usar audios ogg")
        return true
    }
    function puedeCortar() { return motor !== null && typeof motor.recortar === "function" }
    function medir(i) {
        let p = pistas.get(i)
        let queda = Math.max(0, p.total - p.corte)
        pistas.setProperty(i, "duracion", p.largo > 0 ? Math.min(p.largo, queda) : queda)
    }
    property bool actualizando: false
    function actualizarPlugin(version, para) {
        if (actualizando) return
        actualizando = true
        avisar("Para " + para + " hace falta el plugin de audio " + version + ". Descargándolo…")
        function listo(nombre, ok, error) {
            if (nombre !== r.nombrePlugin) return
            plugins.instalado.disconnect(listo)
            r.actualizando = false
            if (ok) r.avisar("Plugin de audio descargado. Si en la PC ya está compilada la versión " + version + ", cerrá Runik y volvé a abrirlo.")
            else r.avisar("No se pudo descargar el plugin de audio: " + error, true)
        }
        plugins.instalado.connect(listo)
        plugins.instalar(nombrePlugin)
    }
    function pedirCortar(i, lado) {         // lado: 1 = del marcador a la derecha, -1 = a la izquierda
        if (grabando || !motor) return
        if (i < 0 || i >= pistas.count) { avisar("Primero elegí el audio que querés cortar", true); return }
        if (!puedeCortar()) { actualizarPlugin("1.2.0", "borrar una parte"); return }
        escucharPronto.stop()
        if (sonando) motor.pausar()
        let p = pistas.get(i)
        let pid = p.pid, donde = pos
        if (!p.leida || donde < p.inicio + 50 || donde > p.inicio + p.duracion - 50) {
            avisar("El marcador no está sobre " + p.titulo, true)
            return
        }
        let texto = "¿Borrar \"" + p.titulo + "\" " + (lado > 0 ? "desde " + mmss(donde, 2) + " hasta el final?" : "desde el comienzo hasta " + mmss(donde, 2) + "?")
        pregunta = { texto: texto, boton: "Borrar", si: () => r.cortar(r.indice(pid), lado, donde) }
        decir(texto)
    }
    function cortar(i, lado, donde) {
        if (i < 0 || grabando) return
        let p = pistas.get(i)
        let d = donde - p.inicio
        if (d <= 0 || d >= p.duracion) return
        if (lado > 0) pistas.setProperty(i, "largo", d)
        else {
            let largo = p.largo > 0 ? p.duracion - d : 0
            pistas.setProperty(i, "corte", p.corte + d)
            pistas.setProperty(i, "inicio", donde)
            pistas.setProperty(i, "largo", largo)
        }
        medir(i)
        aplicarCorte(i)
        decir("Borrado. Se puede recuperar desde las opciones")
    }
    function recuperar(i) {
        if (i < 0 || grabando) return
        let p = pistas.get(i)
        pistas.setProperty(i, "inicio", p.inicio - p.corte)
        pistas.setProperty(i, "corte", 0)
        pistas.setProperty(i, "largo", 0)
        medir(i)
        aplicarCorte(i)
        decir("Audio completo otra vez")
    }
    function aplicarCorte(i) {
        let p = pistas.get(i)
        if (puedeCortar()) motor.recortar(p.pid, p.corte, p.largo > 0 ? p.corte + p.largo : -1)
        cambio()
    }
    // ---------- Unir un clip con el de arriba o el de abajo ----------
    // Se arma un audio nuevo con los dos, cada uno en su lugar, que reemplaza al otro clip.
    // El clip que se movió se borra o queda, según se elija.
    function puedeUnir(i, lado) {
        let j = i + lado
        return i >= 0 && j >= 0 && j < pistas.count && !pistas.get(i).esPista && !pistas.get(j).esPista
               && pistas.get(i).leida && pistas.get(j).leida
    }
    property var uniendo: null          // {pid, otro, borrar, archivo}
    function pedirUnir(i, lado) {
        if (!puedeUnir(i, lado) || grabando || uniendo || preparando()) return
        if (typeof motor.unir !== "function") { actualizarPlugin("1.9.0", "unir clips"); return }
        let p = pistas.get(i), q = pistas.get(i + lado)
        let pid = p.pid, otro = q.pid
        let texto = "Unir \"" + p.titulo + "\" con \"" + q.titulo + "\" (el de " + (lado < 0 ? "arriba" : "abajo") + "). ¿Y \"" + p.titulo + "\"?"
        pregunta = { texto: texto, boton: "Unir y borrar \"" + p.titulo + "\"", si: () => r.unir(pid, otro, true),
                     boton2: "Unir y conservar \"" + p.titulo + "\"", si2: () => r.unir(pid, otro, false) }
        decir(texto)
    }
    function unir(pid, otro, borrar) {
        if (indice(pid) < 0 || indice(otro) < 0 || !motor) return
        if (sonando) motor.pausar()
        let d = new Date()
        let archivo = "union_" + Qt.formatDateTime(d, "yyyy-MM-dd_HH-mm-ss") + "_" + (d.getTime() % 1000) + ".wav"
        uniendo = { pid: pid, otro: otro, borrar: borrar, archivo: archivo }
        motor.unir(otro, pid, carpetaDe(proyecto) + "/" + archivo)
    }
    function unido(ok, inicio) {
        let u2 = uniendo
        uniendo = null
        if (!u2) return
        let j = indice(u2.otro)
        if (!ok || j < 0) { avisar("No se pudieron unir los clips", true); return }
        let q = pistas.get(j)
        // El nuevo ocupa el lugar del otro clip, con su nombre y su color. Volumen y efectos ya van adentro
        let nuevo = { esPista: false, titulo: q.titulo, nombreFijo: q.nombreFijo, tinte: q.tinte, sinGrafica: q.sinGrafica, bloqueada: q.bloqueada,
                      archivo: u2.archivo, origen: u2.archivo, inicio: inicio, volumen: 1 }
        motor.quitar(q.pid)
        pistas.remove(j)
        let id = ponerPista(nuevo)
        pistas.move(pistas.count - 1, j, 1)
        if (u2.borrar) {
            let i = indice(u2.pid)
            if (i >= 0) { motor.quitar(u2.pid); pistas.remove(i) }
        }
        seleccionar(id)
        lista.positionViewAtIndex(indice(id), ListView.Contain)
        cambio()
        decir("Clips unidos" + (u2.borrar ? "" : ". El otro quedó como estaba"))
    }
    function cambiarVolumen(i, v) {
        if (i < 0 || i >= pistas.count) return
        v = Math.round(Math.max(0, Math.min(4, v)) * 100) / 100
        pistas.setProperty(i, "volumen", v)
        motor.volumen(pistas.get(i).pid, v)
        cambio()
    }
    function callar(i) {
        let p = pistas.get(i)
        pistas.setProperty(i, "callada", !p.callada)
        aplicarSilencios()
        cambio()
    }
    // ---------- Escuchar solo el clip de las opciones ----------
    // Calla a los demás en el mezclador, sin tocar el proyecto. Al cerrar las opciones vuelve a sonar todo.
    readonly property int solo: opciones !== 0 && cfg.soloClip ? opciones : 0
    onSoloChanged: aplicarSilencios()
    function aplicarSilencios() {
        if (!motor) return
        let uno = solo !== 0 && indice(solo) >= 0
        for (let i = 0; i < pistas.count; i++) {
            let p = pistas.get(i)
            motor.silenciar(p.pid, uno ? p.pid !== solo : p.callada)
        }
    }
    function alternarSolo() {
        cfg.soloClip = !cfg.soloClip
        decir(cfg.soloClip ? "Solo este audio" : "Todo")
    }
    // ---------- Duplicar (Ctrl+D) ----------
    // La copia queda justo debajo, en el mismo momento, con el mismo volumen, efectos y cortes.
    // Usa el mismo WAV: no ocupa más lugar.
    function duplicar(i) {
        if (grabando || !motor || proyecto === "") return
        if (i < 0 || i >= pistas.count || pistas.get(i).esPista) { decir("Elegí un clip para duplicar"); avisar("Elegí un clip para duplicar", true); return }
        let d = datosDe(pistas.get(i))
        let base = d.titulo.replace(/ copia( \d+)?$/, "") + " copia", titulo = base
        let usado = (t) => { for (let k = 0; k < pistas.count; k++) if (pistas.get(k).titulo === t) return true; return false }
        for (let n = 2; usado(titulo); n++) titulo = base + " " + n
        let id = ponerPista(Object.assign(d, { esPista: false, titulo: titulo, tinte: tinteLibre(), bloqueada: false }))
        pistas.move(pistas.count - 1, i + 1, 1)
        elegir(id)
        lista.positionViewAtIndex(i + 1, ListView.Contain)
        cambio()
        decir("Clip duplicado: " + titulo)
        avisar("Clip duplicado: " + titulo)
    }
    // Cambia el orden de las voces. La pista queda siempre arriba.
    function puedeMover(i, cuanto) {
        let j = i + cuanto
        return i >= 0 && i < pistas.count && !pistas.get(i).esPista && j >= (hayPista ? 1 : 0) && j < pistas.count
    }
    function reordenar(i, cuanto) {
        if (!puedeMover(i, cuanto)) return
        pistas.move(i, i + cuanto, 1)
        elegir(elegida)
        indiceOpciones = indice(opciones)
        lista.positionViewAtIndex(i + cuanto, ListView.Contain)
        cambio()
    }
    function verGrafica(i, si) {
        pistas.setProperty(i, "sinGrafica", !si)
        cambio()
    }
    function abrirOpciones(i) {
        elegir(pistas.get(i).pid)
        opciones = elegida
        indiceOpciones = i
    }
    function pedirBorrar(i) {
        let pid = pistas.get(i).pid
        pregunta = { texto: "¿Eliminar \"" + pistas.get(i).titulo + "\" del proyecto?", boton: "Eliminar", si: () => r.borrarPista(r.indice(pid)) }
    }
    function borrarPista(i) {
        if (i < 0) return
        let pid = pistas.get(i).pid
        motor.quitar(pid)
        pistas.remove(i)
        elegir(elegida === pid ? 0 : elegida)
        cambio()
    }

    // ---------- Marcador y reproducción ----------
    function mmss(ms, decimas) {
        let neg = ms < 0
        ms = Math.abs(Math.round(ms))
        let t = Math.floor(ms / 1000), sg = t % 60
        return (neg ? "-" : "") + Math.floor(t / 60) + ":" + (sg < 10 ? "0" : "") + sg + (decimas ? "." + (decimas === 2 ? String(Math.floor(ms % 1000 / 10)).padStart(2, "0") : Math.floor(ms % 1000 / 100)) : "")
    }
    readonly property real anchoMs: zonaPistas.width / pxMs
    function irA(ms) {
        if (!motor || grabando) return
        motor.ir(Math.max(0, Math.round(ms)))
        if (sonando) puntoInicio = motor.posicion
        seguirMarcador()
    }
    function seguirMarcador() {
        let x = (pos - desde) * pxMs
        if (x < 0 || x > zonaPistas.width * 0.92) desplazar(pos - anchoMs * 0.1)
    }
    function desplazar(ms) {
        let fin = Math.max(motor ? motor.duracion : 0, pos)
        desde = Math.max(0, Math.min(ms, Math.max(0, fin - anchoMs * 0.3)))
    }
    function zoom(k) {
        let x = Math.max(0, Math.min(zonaPistas.width, (pos - desde) * pxMs))     // el marcador queda en su lugar
        pxMs = Math.max(0.002, Math.min(2, pxMs * k))
        desplazar(pos - x / pxMs)
    }
    // Zoom con Ctrl+rueda: el tiempo que está bajo el mouse queda en su lugar
    function zoomEn(k, x) {
        let ms = desde + x / pxMs
        pxMs = Math.max(0.002, Math.min(2, pxMs * k))
        desplazar(ms - x / pxMs)
    }
    function ruedaZoom(w) {
        if (!conCtrl(w)) { w.accepted = false; return }    // sin Ctrl: la lista sube y baja
        let d = w.angleDelta.y !== 0 ? w.angleDelta.y : w.pixelDelta.y * 4
        if (d !== 0) zoomEn(Math.pow(1.25, d / 120), w.x)
        w.accepted = true
    }
    function verTodo() {
        if (!motor || motor.duracion <= 0) return
        pxMs = Math.max(0.002, Math.min(2, zonaPistas.width * 0.95 / motor.duracion))
        desde = 0
    }
    function tocar() {
        sonarAlCargar = 0
        escucharPronto.stop()
        if (sonando) { motor.pausar(); return }
        if (pistas.count === 0) { panel = "audios"; return }
        if (caliente >= 0) motor.ir(Math.round(caliente))           // con cabezal caliente, desde ahí
        puntoInicio = caliente >= 0 ? Math.round(caliente) : (pos >= motor.duracion ? 0 : pos)
        motor.reproducir()
    }
    // ---------- Cabezal caliente ----------
    // Ctrl+clic en el escenario lo pone (línea roja); otro Ctrl+clic lo saca. Mientras está,
    // la reproducción y la grabación empiezan en él y no en el marcador común.
    property real caliente: -1
    readonly property int inicioGrabar: caliente >= 0 ? Math.round(caliente) : pos
    function alternarCaliente(ms) {
        if (grabando || !motor) return
        if (caliente >= 0) { caliente = -1; decir("Cabezal caliente sacado"); avisar("Cabezal caliente sacado"); return }
        caliente = Math.max(0, Math.round(ms))
        decir("Cabezal caliente en " + mmss(caliente))
        avisar("Cabezal caliente en " + mmss(caliente, 2) + ". Grabar y reproducir empiezan ahí")
    }
    function grabarODetener() {
        if (grabando) { motor.detener(); return }
        if (esperandoMicrofono) { motor.detener(); avisar("Grabación cancelada"); return }
        if (faltaCelularUsb()) return
        if (proyecto === "") { panel = "nuevo"; return }
        elegir(0)
        escucharPronto.stop()
        try { accesibilidad.callar() } catch (e) {}     // que la voz no se meta en el micrófono
        if (caliente >= 0) { if (sonando) motor.pausar(); motor.ir(Math.round(caliente)) }     // graba desde el cabezal caliente
        let d = new Date()
        motor.grabar(carpetaDe(proyecto) + "/voz_" + Qt.formatDateTime(d, "yyyy-MM-dd_HH-mm-ss") + "_" + (d.getTime() % 1000) + ".wav")
    }

    // ---------- Proyecto en el celular ----------
    function datosDe(p) {
        let d = { archivo: p.archivo, titulo: p.titulo, inicio: p.inicio, volumen: p.volumen, callada: p.callada, sinGrafica: p.sinGrafica,
                  bloqueada: p.bloqueada,
                  tinte: p.tinte, origen: p.origen, nombreFijo: p.nombreFijo, corte: p.corte, largo: p.largo,
                  eqEscala: 2 }
        for (let k of clavesEfectos) d[k] = p[k]
        return d
    }
    function datosProyecto() {
        let o = { app: "audio-mix", version: 1, nombre: proyecto, fecha: Date.now(), pista: null, voces: [], track: track }
        for (let i = 0; i < pistas.count; i++) {
            let p = pistas.get(i)
            let d = datosDe(p)
            if (p.esPista) o.pista = d; else o.voces.push(d)
        }
        return o
    }
    Timer { id: guardarPronto; interval: 800; onTriggered: r.guardarLocal() }
    function cambio() {
        sinMandar = true
        guardarPronto.restart()
        if (!restaurando) {                     // para Ctrl+Z: lo de seguido (ej. arrastrar) cuenta como un solo paso
            if (!grupoCambios.running) estadoAntes = estadoActual
            grupoCambios.restart()
        }
    }

    // ---------- Deshacer (Ctrl+Z) y rehacer (Ctrl+Y) ----------
    // Se guarda una foto del proyecto antes de cada cambio: grabar, borrar, mover, cortar, unir,
    // volumen, efectos, nombres, orden… Ctrl+Z vuelve a la foto anterior y Ctrl+Y a la siguiente.
    // Los WAV no se borran del celular, por eso se pueden recuperar.
    property string estadoActual: ""
    property string estadoAntes: ""
    property var historial: []
    property var futuros: []
    property bool restaurando: false
    Timer { id: grupoCambios; interval: 700; onTriggered: r.cerrarGrupo() }
    function foto() {
        let o = datosProyecto()
        return JSON.stringify({ pista: o.pista, voces: o.voces })
    }
    function cerrarGrupo() {
        grupoCambios.stop()
        let ahora = foto()
        if (estadoAntes !== "" && ahora !== estadoAntes) {
            let h = historial.slice(); h.push(estadoAntes)
            if (h.length > 100) h.shift()
            historial = h
            futuros = []
        }
        estadoActual = ahora
    }
    function deshacer() {
        if (grabando || proyecto === "" || !motor) return
        if (grupoCambios.running) cerrarGrupo()
        if (historial.length === 0) { decir("No hay nada para deshacer"); avisar("No hay nada para deshacer", true); return }
        let h = historial.slice(), f = futuros.slice()
        let destino = h.pop()
        f.push(estadoActual)
        historial = h; futuros = f
        aplicarEstado(destino)
        avisar("Deshecho (Ctrl+Y lo rehace)"); decir("Deshecho")
    }
    function rehacerCambio() {
        if (grabando || proyecto === "" || !motor) return
        if (grupoCambios.running) cerrarGrupo()
        if (futuros.length === 0) { decir("No hay nada para rehacer"); avisar("No hay nada para rehacer", true); return }
        let h = historial.slice(), f = futuros.slice()
        let destino = f.pop()
        h.push(estadoActual)
        historial = h; futuros = f
        aplicarEstado(destino)
        avisar("Rehecho"); decir("Rehecho")
    }
    // Deja el proyecto como en la foto: lo que ya está se ajusta, lo que falta se agrega y lo que sobra se saca
    function aplicarEstado(texto) {
        let e = JSON.parse(texto)
        let destino = (e.pista ? [Object.assign({}, e.pista, { esPista: true })] : [])
                      .concat(e.voces.map(v => Object.assign({}, v, { esPista: false })))
        if (sonando) motor.pausar()
        escucharPronto.stop()
        restaurando = true
        let usados = {}, orden = []
        for (let d of destino) {
            let i = -1
            for (let k = 0; k < pistas.count; k++) {
                let p = pistas.get(k)
                if (!usados[p.pid] && p.archivo === d.archivo && p.esPista === d.esPista) { i = k; break }
            }
            if (i < 0) {
                if (!u.fileExist(carpetaDe(proyecto) + "/" + d.archivo)) { avisar("Ya no está el audio de \"" + d.titulo + "\"", true); continue }
                let id = ponerPista(d)
                usados[id] = true; orden.push(id)
                continue
            }
            let p = pistas.get(i)
            usados[p.pid] = true; orden.push(p.pid)
            for (let k of ["titulo", "nombreFijo", "tinte", "sinGrafica", "bloqueada", "origen"])
                if (d[k] !== undefined && p[k] !== d[k]) pistas.setProperty(i, k, d[k])
            let corteAntes = p.corte
            let corte = Math.round(Number(d.corte) || 0), largo = Math.round(Number(d.largo) || 0), inicio = Math.round(Number(d.inicio) || 0)
            if (p.corte !== corte || p.largo !== largo) {
                pistas.setProperty(i, "corte", corte); pistas.setProperty(i, "largo", largo)
                if (puedeCortar()) motor.recortar(p.pid, corte, largo > 0 ? corte + largo : -1)
                medir(i)
            }
            if (pistas.get(i).inicio !== inicio || corteAntes !== corte) { pistas.setProperty(i, "inicio", inicio); motor.mover(p.pid, inicio - corte) }
            let vol = d.volumen === undefined ? 1 : Number(d.volumen)
            if (pistas.get(i).volumen !== vol) { pistas.setProperty(i, "volumen", vol); motor.volumen(p.pid, vol) }
            let callada = d.callada === true
            if (pistas.get(i).callada !== callada) { pistas.setProperty(i, "callada", callada); motor.silenciar(p.pid, callada) }
            let ef = false
            for (let k of clavesEfectos) { let n = valorEfecto(k, d[k]); if (pistas.get(i)[k] !== n) { pistas.setProperty(i, k, n); ef = true } }
            if (ef && hayEfectos()) mandarEfectos(p.pid, pistas.get(i))
        }
        for (let k = pistas.count - 1; k >= 0; k--) {          // lo que no está en la foto
            let p = pistas.get(k)
            if (!usados[p.pid]) { motor.quitar(p.pid); pistas.remove(k) }
        }
        for (let n = 0; n < orden.length; n++) {               // mismo orden que en la foto
            let k = indice(orden[n])
            if (k >= 0 && k !== n) pistas.move(k, n, 1)
        }
        elegir(indice(elegida) >= 0 ? elegida : 0)
        if (opciones !== 0) { indiceOpciones = indice(opciones); if (indiceOpciones < 0) opciones = 0 }
        aplicarSilencios()
        estadoActual = texto
        cambio()
        restaurando = false
    }
    function guardarLocal() {
        guardarPronto.stop()
        if (proyecto === "") return false
        let o = datosProyecto()
        o.sinMandar = sinMandar
        if (u.setFile(carpetaDe(proyecto) + "/proyecto.json", JSON.stringify(o, null, 2))) return true
        avisar("No se pudo guardar el proyecto en el celular", true)
        return false
    }
    function vaciar() {
        if (proyecto !== "") guardarLocal()
        motor.limpiar()
        pistas.clear()
        elegir(0)
        ultimaElegida = 0
        objetivo = "audio"
        pistaPedida = ""
        sonarAlCargar = 0
        escucharPronto.stop()
        track = ({})
        desde = 0
        mezcla = ""
        caliente = -1
        historial = []
        futuros = []
        grupoCambios.stop()
        estadoActual = JSON.stringify({ pista: null, voces: [] })
    }
    function nuevoProyecto(nombre) {
        if (mandando) { avisar("Esperá a que termine de pasar el proyecto", true); return }
        nombre = limpiarNombre(nombre)
        if (nombre === "") { avisar("Falta el nombre del proyecto", true); return }
        if (u.fileExist(carpetaDe(nombre) + "/proyecto.json")) { avisar("Ya hay un proyecto con ese nombre", true); return }
        if (!u.folderExist(carpetaDe(nombre)) && !u.mkdir(carpetaDe(nombre))) { avisar("No se pudo crear la carpeta del proyecto", true); return }
        vaciar()
        proyecto = nombre
        cfg.ultimo = nombre
        sinMandar = true
        guardarLocal()
        panel = "audios"
    }
    function abrirProyecto(nombre) {
        if (mandando) { avisar("Esperá a que termine de pasar el proyecto", true); return }
        let o = null
        try { o = JSON.parse(u.getFile(carpetaDe(nombre) + "/proyecto.json")) } catch (e) {}
        if (!o || !Array.isArray(o.voces)) { avisar("No se pudo leer el proyecto " + nombre, true); return }
        vaciar()
        proyecto = nombre
        cfg.ultimo = nombre
        track = o.track && typeof o.track === "object" ? o.track : ({})
        if (o.pista) ponerPista(Object.assign({}, o.pista, { esPista: true }))
        for (let v of o.voces) ponerPista(Object.assign({}, v, { esPista: false }))
        sinMandar = o.sinMandar !== false
        panel = ""
        grupoCambios.stop()
        estadoActual = foto()
    }
    function proyectosLocales() {
        let L = []
        for (let n of u.getFolderFileList(raiz + "/proyectos"))
            if (n[0] !== "." && u.fileExist(carpetaDe(n) + "/proyecto.json")) L.push(n)
        return L
    }
    function nombreLibre() {
        for (let i = 1; ; i++) if (!u.fileExist(carpetaDe("Demo " + i) + "/proyecto.json")) return "Demo " + i
    }

    // ---------- Proyecto en la PC ----------
    property string progreso: ""
    function mandarProyecto() {
        if (mandando || proyecto === "" || !guardarLocal()) return
        let nombre = proyecto
        let carpeta = carpetaDe(nombre)
        let ruta = "/mix/proyecto/" + nombre
        let o = datosProyecto()
        let archivos = o.voces.map(v => v.archivo)
        if (o.pista) archivos.unshift(o.pista.archivo)
        archivos = archivos.filter((a, k) => archivos.indexOf(a) === k)        // los clips duplicados comparten el audio
        // Se sube una copia del JSON: el de la carpeta puede cambiar mientras tanto
        let copia = carpeta + "/.mandar.json"
        if (!u.setFile(copia, JSON.stringify(o, null, 2))) { avisar("No se pudo preparar el proyecto", true); return }
        mandando = true
        sinMandar = false           // si se cambia algo mientras se manda, vuelve a ponerse
        progreso = "Conectando con la PC…"
        function fin(error) {
            mandando = false
            progreso = ""
            u.deleteFile(copia)
            if (error !== "") { if (r.proyecto === nombre) r.sinMandar = true; r.avisar("No se pudo guardar en la PC: " + error + ". Quedó guardado en el celular.", true) }
            else r.avisar("Proyecto guardado en la PC")
            if (r.proyecto === nombre) r.guardarLocal()
        }
        pc.pedir("GET", ruta, null, function (ok, hay, error) {
            if (!ok) { fin(error); return }
            let tam = {}
            for (let a of hay || []) tam[a.nombre] = a.bytes
            let faltan = archivos.filter(a => tam[a] === undefined || tam[a] !== r.red.bytes(carpeta + "/" + a))
            let n = 0
            function otro() {
                if (n >= faltan.length) {           // el JSON va al final: nunca nombra algo que falta
                    r.progreso = "Guardando en la PC…"
                    pc.pedir("PUT", ruta + "/proyecto.json", { subir: copia }, (ok, d, error) => fin(ok ? "" : error))
                    return
                }
                let a = faltan[n++]
                let texto = "Mandando " + n + " de " + faltan.length
                r.progreso = texto + "…"
                pc.pedir("PUT", ruta + "/" + a, { subir: carpeta + "/" + a, avance: p => r.progreso = texto + ": " + Math.round(p * 100) + "%" },
                    function (ok, d, error) { if (ok) otro(); else fin(error) })
            }
            otro()
        })
    }
    function traerProyecto(nombre) {
        if (mandando) return
        mandando = true
        progreso = "Bajando " + nombre + "…"
        let carpeta = carpetaDe(nombre)
        let ruta = "/mix/proyecto/" + nombre
        let temporal = carpeta + "/.bajado.json"
        function fin(error) {
            r.mandando = false
            r.progreso = ""
            if (error !== "") { u.deleteFile(temporal); r.avisar("No se pudo bajar el proyecto: " + error, true) }
        }
        pc.pedir("GET", ruta, null, function (ok, hay, error) {
            if (!ok) { fin(error); return }
            let tam = {}
            for (let a of hay || []) tam[a.nombre] = a.bytes
            pc.pedir("GET", ruta + "/proyecto.json", { bajar: temporal }, function (ok, d, error) {
                if (!ok) { fin(error); return }
                let o = null
                try { o = JSON.parse(u.getFile(temporal)) } catch (e) {}
                if (!o || !Array.isArray(o.voces)) { fin("el proyecto está dañado"); return }
                let archivos = o.voces.map(v => String(v.archivo))
                if (o.pista) archivos.unshift(String(o.pista.archivo))
                archivos = archivos.filter((a, k) => archivos.indexOf(a) === k)
                if (archivos.some(a => a.indexOf("/") >= 0 || a[0] === ".")) { fin("el proyecto está dañado"); return }
                let faltan = archivos.filter(a => r.red.bytes(carpeta + "/" + a) !== tam[a])
                let n = 0
                function otro() {
                    if (n >= faltan.length) {
                        // Recién ahora se reemplaza lo que había en el celular
                        if (r.proyecto === nombre) { r.motor.limpiar(); pistas.clear(); r.proyecto = "" }
                        o.sinMandar = false
                        u.setFile(carpeta + "/proyecto.json", JSON.stringify(o, null, 2))
                        u.deleteFile(temporal)
                        fin("")
                        r.abrirProyecto(nombre)
                        r.avisar("Proyecto bajado de la PC")
                        return
                    }
                    let a = faltan[n++]
                    let texto = "Bajando " + n + " de " + faltan.length
                    r.progreso = texto + "…"
                    pc.pedir("GET", ruta + "/" + a, { bajar: carpeta + "/" + a, avance: p => r.progreso = texto + ": " + Math.round(p * 100) + "%" },
                        function (ok, d, error) { if (ok) otro(); else fin(error) })
                }
                otro()
            })
        })
    }

    // ---------- Listas de audios ----------
    property var audiosPc: []
    property var audiosCel: []
    property var proyectosPc: []
    property var proyectosCel: []
    property bool pidiendo: false
    property string errorLista: ""
    property string bajandoAudio: ""
    property real parteAudio: 0
    function leerCelular() {
        let doc = String(u.getPath(3))
        let sd = doc.replace(/\/Documents$/, "")
        let L = []
        for (let c of [carpetaAudios, doc + "/wsrungui", doc + "/Grabaciones", sd + "/Music", sd + "/Download"]) {
            let x = u.getFileList(c, filtroAudios)
            for (let i = 0; i < x.length; i++) {
                let ruta = String(x[i])
                L.push({ ruta: ruta, nombre: ruta.slice(ruta.lastIndexOf("/") + 1), carpeta: c.slice(c.lastIndexOf("/") + 1) })
            }
        }
        L.sort((a, b) => a.nombre.toLowerCase() < b.nombre.toLowerCase() ? -1 : 1)
        audiosCel = L
    }
    function rutaBajado(nombre) {
        for (let a of audiosCel) if (a.nombre === nombre && (a.carpeta === "audios" || a.carpeta === "wsrungui")) return a.ruta
        return ""
    }
    function pedirLista(ruta, propiedad) {
        pidiendo = true
        errorLista = ""
        pc.pedir("GET", ruta, null, function (ok, datos, error) {
            r.pidiendo = false
            if (ok) r[propiedad] = Array.isArray(datos) ? datos : []
            else r.errorLista = error
        })
    }
    // ---------- Escucha previa, en la lista de audios ----------
    // Con otro Multipista: no toca las pistas ni el marcador del proyecto.
    property var oido: null
    property int oidoPid: 0
    property string oidaRuta: ""        // el audio que se está escuchando
    property bool oidoLeyendo: false
    readonly property bool oyendo: oido !== null && oido.reproduciendo
    Connections {
        target: r.oido
        function onCargada(id, duracion) {
            if (id !== r.oidoPid) return
            r.oidoLeyendo = false
            r.oido.reproducir()
        }
        function onNoCargada(id, error) {
            if (id !== r.oidoPid) return
            r.pararPrevia()
            r.avisar("No se pudo escuchar: " + error, true)
        }
        function onFallo(error) { r.avisar(error, true) }
    }
    function previa(ruta) {
        if (grabando || !motor || ruta === "" || faltaParaOgg(ruta)) return
        if (sonando) motor.pausar()
        if (ruta === oidaRuta) {
            if (oidoLeyendo) return
            if (oyendo) oido.pausar(); else oido.reproducir()
            return
        }
        pararPrevia()
        if (!oido) {
            try {
                oido = Qt.createQmlObject('import runik.AudioRecord; Multipista { }', r, 'oido')
                if (typeof oido.salidas === "function") oido.salida = motor.salida
            }
            catch (e) { avisar("No se pudo preparar la escucha previa: " + e, true); return }
        }
        oidaRuta = ruta
        oidoLeyendo = true
        oidoPid = oido.agregar(ruta, 0, 1)
    }
    function pararPrevia() {
        oidoPid = 0
        oidaRuta = ""
        oidoLeyendo = false
        if (oido) oido.limpiar()
    }
    function saltarPrevia(ms) {
        if (oido && !oidoLeyendo) oido.ir(Math.max(0, Math.min(oido.duracion, oido.posicion + ms)))
    }

    // escuchar: al terminar de bajar, lo reproduce
    function bajarAudio(nombre, escuchar) {
        if (bajandoAudio !== "") return
        bajandoAudio = nombre
        parteAudio = 0
        pc.pedir("GET", "/mix/audio/" + nombre, { bajar: carpetaAudios + "/" + nombre, avance: p => r.parteAudio = p },
            function (ok, d, error) {
                r.bajandoAudio = ""
                r.leerCelular()
                if (!ok) r.avisar("No se pudo bajar: " + error, true)
                else if (escuchar && r.panel === "audios" && pAudios.pestana === 0) r.previa(r.rutaBajado(nombre))
            })
    }

    // ---------- Flechas arriba y abajo del teclado ----------
    // Con la pista elegida (o sin pista todavía) pasan por los audios de audio-mix/pistas
    // de wsrun. Con una voz elegida, van al audio de arriba o de abajo.
    readonly property string carpetaPistas: raiz + "/pistas"
    property var pistasPc: []           // {nombre, bytes}, por orden alfabético
    property real pistasLeidas: 0       // cuándo se pidió la lista
    property bool pidiendoPistas: false
    property string pistaPedida: ""     // a la que se llegó con las flechas y todavía no está puesta
    property string bajandoPista: ""
    property int sonarAlCargar: 0       // pid de la pista que sigue sonando al terminar de cargar
    readonly property bool flechas: motor !== null && panel === "" && pregunta === null && opciones === 0
                                    && mezcla === "" && proyecto !== "" && !grabando
    Shortcut { sequence: "Up"; enabled: r.flechas; onActivated: r.flecha(-1); onActivatedAmbiguously: r.flecha(-1) }
    Shortcut { sequence: "Down"; enabled: r.flechas; onActivated: r.flecha(1); onActivatedAmbiguously: r.flecha(1) }
    // Ctrl + ↑ ↓: otra canción para la pista, de las de audio-mix/pistas de wsrun
    Shortcut { sequence: "Ctrl+Up"; enabled: r.flechas; onActivated: r.pasarPista(-1); onActivatedAmbiguously: r.pasarPista(-1) }
    Shortcut { sequence: "Ctrl+Down"; enabled: r.flechas; onActivated: r.pasarPista(1); onActivatedAmbiguously: r.pasarPista(1) }
    // A los costados: el audio elegido se corre 500 ms, 100 con Shift o 20 con Ctrl. Con Ctrl+Shift se mueve
    // el marcador, y con Ctrl+Tab se borra lo que hay de un lado del marcador.
    // Ctrl+C: captura de toda la GUI y opción de compartirla con otras aplicaciones
    Shortcut { sequence: "Ctrl+C"; onActivated: r.capturar(); onActivatedAmbiguously: r.capturar() }
    // Ctrl+G: grabar o dejar de grabar
    Shortcut { sequence: "Ctrl+G"; enabled: r.motor !== null && !r.escribiendo && r.pregunta === null
               onActivated: r.grabarODetener(); onActivatedAmbiguously: r.grabarODetener() }
    // Ctrl+A: GUI simple o avanzada
    Shortcut { sequence: "Ctrl+A"; onActivated: r.cambiarModo(); onActivatedAmbiguously: r.cambiarModo() }
    function cambiarModo() {
        cfg.avanzado = !cfg.avanzado
        if (!cfg.avanzado && monitoreando) motor.monitor = false     // el monitor solo está en la avanzada
        decir(cfg.avanzado ? "Modo avanzado" : "Modo simple")
        avisar(cfg.avanzado ? "Modo avanzado" : "Modo simple")
    }
    property bool capturando: false
    function capturar() {
        if (capturando) return
        let carpeta = raiz + "/capturas"
        if (!u.folderExist(carpeta) && !u.mkdir(carpeta)) { avisar("No se pudo crear la carpeta de capturas", true); return }
        let d = new Date()
        let dos = (n) => String(n).padStart(2, "0")
        let ruta = carpeta + "/captura_" + d.getFullYear() + dos(d.getMonth() + 1) + dos(d.getDate()) + "_"
                   + dos(d.getHours()) + dos(d.getMinutes()) + dos(d.getSeconds()) + ".png"
        capturando = true
        let ok = r.grabToImage(function (res) {
            r.capturando = false
            if (!res.saveToFile(ruta)) { r.avisar("No se pudo guardar la captura", true); return }
            if (Qt.platform.os !== "android") { r.avisar("Captura guardada en " + ruta); return }
            r.pregunta = { texto: "Captura guardada:\n" + ruta.split("/").pop() + "\n¿Compartirla?", boton: "Compartir",
                           si: () => r.compartirCaptura(ruta) }
        })
        if (!ok) { capturando = false; avisar("No se pudo capturar la pantalla", true) }
    }
    function compartirCaptura(ruta) {
        let ok = false
        try { ok = AndroidShare.compartirArchivo(ruta, "image/png", "Compartir la captura") } catch (e) {}
        if (!ok) avisar("No se pudo compartir la captura", true)
    }
    component Tecla: Shortcut {
        signal apretada()
        enabled: r.flechas
        onActivated: apretada()
        onActivatedAmbiguously: apretada()
    }
    // Supr: eliminar el clip elegido (pregunta antes). Ctrl+Z / Ctrl+Y: deshacer y rehacer clips
    Tecla { sequence: "Delete"; autoRepeat: false; enabled: r.flechas && !r.escribiendo && !r.grabando
            onApretada: {
                let i = r.indiceElegida
                if (i < 0 || i >= pistas.count) { r.decir("No hay ningún clip elegido"); return }
                if (pistas.get(i).esPista) { r.decir("La pista no se borra con Suprimir"); r.avisar("La pista no se borra con Suprimir", true); return }
                r.pedirBorrar(i)
            } }
    Tecla { sequence: "Ctrl+D"; autoRepeat: false; enabled: r.flechas && !r.escribiendo; onApretada: r.duplicar(r.indiceElegida) }
    // Ctrl+B: cierra o abre el candado del audio elegido
    Tecla { sequence: "Ctrl+B"; autoRepeat: false; enabled: r.flechas && !r.escribiendo; onApretada: r.alternarBloqueo(r.indiceElegida) }
    Tecla { sequence: "Ctrl+Z"; enabled: r.flechas && !r.escribiendo; onApretada: r.deshacer() }
    Tecla { sequence: "Ctrl+Y"; enabled: r.flechas && !r.escribiendo; onApretada: r.rehacerCambio() }
    // Ctrl+0: el audio elegido, al comienzo. Ctrl+1: donde está el cabezal caliente o, si no está, el marcador
    Tecla { sequences: ["Ctrl+0", "Ctrl+Num+0"]; autoRepeat: false; enabled: r.flechas && !r.escribiendo; onApretada: r.ubicar(0, "el comienzo") }
    Tecla { sequences: ["Ctrl+1", "Ctrl+Num+1"]; autoRepeat: false; enabled: r.flechas && !r.escribiendo
            onApretada: r.ubicar(r.inicioGrabar, r.caliente >= 0 ? "el cabezal caliente" : "el cabezal") }
    Tecla { sequence: "Left"; onApretada: r.costado(-500) }
    Tecla { sequence: "Right"; onApretada: r.costado(500) }
    Tecla { sequence: "Shift+Left"; enabled: r.flechas && !r.escribiendo; onApretada: r.costado(-100) }
    Tecla { sequence: "Shift+Right"; enabled: r.flechas && !r.escribiendo; onApretada: r.costado(100) }
    Tecla { sequence: "Ctrl+Left"; onApretada: if (r.tabApretada) r.pedirCortar(r.indiceElegida, -1); else r.costado(-20) }
    Tecla { sequence: "Ctrl+Right"; onApretada: if (r.tabApretada) r.pedirCortar(r.indiceElegida, 1); else r.costado(20) }
    Tecla { sequence: "Ctrl+Shift+Left"; onApretada: r.moverMarcador(-500) }
    Tecla { sequence: "Ctrl+Shift+Right"; onApretada: r.moverMarcador(500) }
    // Ctrl+S: la salida de audio siguiente (auriculares, parlante, Bluetooth…)
    Tecla { sequence: "Ctrl+S"; autoRepeat: false; enabled: r.motor !== null && !r.escribiendo; onApretada: r.siguienteSalida() }
    function siguienteSalida() {
        if (typeof motor.salidas !== "function") { actualizarPlugin("1.3.0", "cambiar la salida de audio"); return }
        let L = motor.salidas()
        if (L.length === 0) { avisar("No se encontraron salidas de audio", true); return }
        let i = L.findIndex(x => x.clave === cfg.salida)
        let o = L[(i + 1) % L.length]
        cfg.salida = o.clave
        ponerSalida(o.id)
        decir((L.length === 1 ? "Solo hay una salida: " : "Sale por ") + o.texto + (grabando ? ". Vale después de grabar" : ""))
    }
    function ponerSalida(id) {
        motor.salida = id
        if (oido) oido.salida = id
    }
    // Al abrir: la que se había elegido, si está conectada
    function salidaGuardada() {
        if (cfg.salida === "" || typeof motor.salidas !== "function") return
        let o = motor.salidas().find(x => x.clave === cfg.salida)
        if (o) ponerSalida(o.id)
    }
    // ---------- Micrófono ----------
    // Sin elegir nada se usa el del celular, aunque haya un auricular o un adaptador USB conectado.
    // Si el elegido no está conectado, también.
    property var microfonos: []         // los conectados: [{id, clave, tipo, texto}], los del celular primero
    readonly property string claveMicrofono: {      // el que se va a usar, de los conectados
        if (microfonos.some(x => x.clave === cfg.microfono)) return cfg.microfono
        return microfonos.length > 0 ? microfonos[0].clave : ""
    }
    readonly property string textoMicrofono: {
        let o = microfonos.find(x => x.clave === claveMicrofono)
        return o ? o.texto : enLinux ? "el de la PC" : "Celular"
    }
    // En Runik Linux también sirve el micrófono de un celular enchufado por USB (scrcpy, desde el plugin 1.15.0)
    readonly property bool enLinux: Qt.platform.os === "linux"
    function hayCelularUsb() { return motor !== null && typeof motor.conectarMicrofono === "function" }
    readonly property bool esperandoMicrofono: motor !== null && motor.esperandoMicrofono === true
    property bool probandoMicrofono: false
    onEsperandoMicrofonoChanged: if (esperandoMicrofono) avisar("Conectando el micrófono del celular. Si el celular pregunta, aceptá la depuración USB")
    Connections {
        target: r.hayCelularUsb() ? r.motor : null
        function onMicrofonoListo(ok, error) {
            if (!r.probandoMicrofono) return
            r.probandoMicrofono = false
            if (ok) r.decir("El micrófono del celular está listo")
            else r.avisar("No se pudo usar el micrófono del celular: " + error, true)
        }
    }
    // El elegido es un celular que no está enchufado: se grabaría en silencio con otro micrófono
    function faltaCelularUsb() {
        if (!enLinux || cfg.microfono.indexOf("celular:") !== 0) return false
        leerMicrofonos()
        if (microfonos.some(x => x.tipo === "celular")) return false
        avisar("No encuentro el celular por USB. Enchufalo con la depuración USB activada, o elegí otro micrófono", true)
        return true
    }
    function hayMicrofonos() { return motor !== null && typeof motor.microfonos === "function" }
    function leerMicrofonos() { if (hayMicrofonos()) microfonos = motor.microfonos() }
    function abrirMicrofonos() {
        if (!motor || grabando) return
        if (!hayMicrofonos()) { actualizarPlugin("1.10.0", "elegir el micrófono"); return }
        panel = "microfono"
    }
    function elegirMicrofono(o) {
        cfg.microfono = o.clave
        motor.microfono = o.clave
        panel = ""
        if (enLinux && o.tipo === "celular" && hayCelularUsb()) {
            probandoMicrofono = true
            avisar("Conectando el micrófono del celular. Si el celular pregunta, aceptá la depuración USB")
            motor.conectarMicrofono()
        } else {
            probandoMicrofono = false
            decir("Micrófono: " + o.texto)
        }
        if (monitoreando) tVerMicrofono.restart()
    }
    // Android puede no hacer caso: se mira cuál quedó abierto de verdad y, si es otro, se avisa
    Timer { id: tVerMicrofono; interval: 700; onTriggered: r.verMicrofono() }
    onMonitoreandoChanged: if (monitoreando) tVerMicrofono.restart()
    onGrabandoChanged: if (grabando) {
        if (enLinux) try { accesibilidad.callar() } catch (e) {}      // el aviso de que se estaba conectando
        tVerMicrofono.restart()
    }
    function verMicrofono() {
        if (!hayMicrofonos() || (!monitoreando && !grabando)) return
        leerMicrofonos()
        let o = motor.microfonoEnUso()
        if (o.clave !== undefined && claveMicrofono !== "" && o.clave !== claveMicrofono)
            avisar((enLinux ? "Se está usando otro micrófono: " : "Android está usando otro micrófono: ") + o.texto, true)
    }

    // ---------- Monitor de la voz ----------
    readonly property bool monitoreando: motor !== null && motor.monitor === true
    property bool pluginPedido: false       // una sola vez: el nuevo se usa recién al volver a abrir Runik
    function monitor() {
        if (!motor) return
        if (typeof motor.monitor === "undefined") { actualizarPlugin("1.8.0", "monitorear la voz"); return }
        motor.volumenMonitor = cfg.volMonitor
        motor.monitor = !motor.monitor
        // Hasta la 1.15.0, en Runik Linux el micrófono de un celular por USB se oía entrecortado
        if (motor.monitor && Qt.platform.os === "linux" && !pluginPedido && !pluginAlMenos("1.15.1")) {
            pluginPedido = true
            actualizarPlugin("1.15.1", "que el monitor no se oiga entrecortado")
        }
        Qt.callLater(() => r.decir(r.monitoreando ? "Monitor prendido. Usá auriculares para que no acople" : "Monitor apagado"))
    }
    function volumenMonitor(d) {
        cfg.volMonitor = Math.round(Math.max(0, Math.min(2, cfg.volMonitor + d)) * 10) / 10
        if (monitoreando) motor.volumenMonitor = cfg.volMonitor
        if (typeof accesibilidad !== "undefined") r.hablar("Monitor " + Math.round(cfg.volMonitor * 100) + "%")
    }
    function moverMarcador(ms) { irA(Math.min(pos + ms, motor.duracion)) }
    // Espacio: reproducir y pausar en cualquier pantalla, salvo al escribir en un campo
    readonly property bool escribiendo: cNombre.activeFocus || cTitulo.activeFocus || cLocal.activeFocus
                                        || cInternet.activeFocus || cClave.activeFocus || cAjuste.activeFocus
                                        || tArchivo.activeFocus || tTitulo.activeFocus || tAutor.activeFocus || tNumero.activeFocus
                                        || tAlbum.activeFocus || tGenero.activeFocus || tComentario.activeFocus
    Tecla {
        sequence: "Space"; autoRepeat: false
        enabled: r.motor !== null && !r.grabando && !r.escribiendo && (pistas.count > 0 || r.panel === "")
        onApretada: if (r.panel === "audios" && r.oidaRuta !== "") r.previa(r.oidaRuta); else r.tocar()
    }
    // Las preguntas se contestan con Enter (el botón marcado) o Escape; las flechas cambian el botón marcado
    property int marcada: 0             // 0 = primer botón, 1 = segundo (si hay), el último = No / Cancelar
    readonly property var respuestas: pregunta ? (pregunta.boton2 !== undefined ? [true, 2, false] : [true, false]) : []
    onPreguntaChanged: {
        marcada = 0
        if (pregunta && enLinux) hablar(pregunta.texto + " Enter: " + pregunta.boton + ". Escape: " + (pregunta.boton2 !== undefined ? "Cancelar" : "No"))
    }
    function marcar(d) {
        if (!pregunta) return
        marcada = (marcada + d + respuestas.length) % respuestas.length
        let r2 = respuestas[marcada]
        decir(r2 === true ? pregunta.boton : r2 === 2 ? pregunta.boton2 : (pregunta.boton2 !== undefined ? "Cancelar" : "No"))
    }
    Tecla { sequence: "Up"; enabled: r.pregunta !== null; onApretada: r.marcar(-1) }
    Tecla { sequence: "Left"; enabled: r.pregunta !== null; onApretada: r.marcar(-1) }
    Tecla { sequence: "Down"; enabled: r.pregunta !== null; onApretada: r.marcar(1) }
    Tecla { sequence: "Right"; enabled: r.pregunta !== null; onApretada: r.marcar(1) }
    Tecla { sequence: "Return"; autoRepeat: false; enabled: r.pregunta !== null; onApretada: r.contestar(r.respuestas[r.marcada]) }
    Tecla { sequence: "Enter"; autoRepeat: false; enabled: r.pregunta !== null; onApretada: r.contestar(r.respuestas[r.marcada]) }
    Tecla { sequence: "Escape"; autoRepeat: false; enabled: r.pregunta !== null; onApretada: r.contestar(false) }
    // Escape retrocede de a un paso. Al final, pregunta si cerrar
    Tecla { sequence: "Escape"; autoRepeat: false; enabled: r.pregunta === null; onApretada: r.pedirSalir(true) }
    // si: true = el primer botón, 2 = el segundo (si hay), false = no
    function contestar(si) {
        let p = pregunta
        pregunta = null
        if (!p) return
        if (si === 2 && p.si2) p.si2()
        else if (si === true) p.si()
    }
    // Tab no es un modificador para Qt: se anota acá mientras está apretada
    property bool tabApretada: false
    // En Android la rueda y los clics del mouse a veces llegan sin el Ctrl: también se anota acá
    property bool ctrlApretado: false
    function conCtrl(e) { return (e.modifiers & Qt.ControlModifier) !== 0 || ctrlApretado }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Control) { r.ctrlApretado = true; r.tabUsada = true }
        else if (e.key === Qt.Key_Tab) {
            if (!e.isAutoRepeat) { r.tabApretada = true; r.tabUsada = r.conCtrl(e) }
            e.accepted = true
        }
    }
    Keys.onReleased: (e) => {
        if (e.isAutoRepeat) return
        if (e.key === Qt.Key_Tab) {
            let sola = r.tabApretada && !r.tabUsada
            r.tabApretada = false
            e.accepted = true
            if (sola && r.flechas && !r.escribiendo) r.siguienteObjetivo()
        }
        else if (e.key === Qt.Key_Control) { r.tabApretada = false; r.ctrlApretado = false }
    }
    // ---------- Tab: qué desplazan las flechas de los costados ----------
    // Cada toque pasa al siguiente: el cabezal, el cabezal caliente (si está puesto) y el último
    // audio elegido. Se cambia al soltar Tab, porque Ctrl+Tab+flecha corta.
    property string objetivo: "audio"   // "audio", "cabezal" o "caliente"
    property int ultimaElegida: 0       // pid del último audio elegido, aunque ya no lo esté
    property bool tabUsada: false       // esta vez Tab se apretó junto con Ctrl
    onCalienteChanged: if (caliente < 0 && objetivo === "caliente") objetivo = "cabezal"
    function siguienteObjetivo() {
        if (objetivo === "audio") { objetivo = "cabezal"; decir("Desplazar cabezal"); return }
        if (objetivo === "cabezal" && caliente >= 0) { objetivo = "caliente"; decir("Desplazar cabezal caliente"); return }
        if (pistas.count === 0) { objetivo = "cabezal"; decir("Desplazar cabezal"); return }
        if (indiceElegida < 0) elegir(pistas.get(Math.max(0, indice(ultimaElegida))).pid)
        objetivo = "audio"
        lista.positionViewAtIndex(indiceElegida, ListView.Contain)
        decir(pistas.get(indiceElegida).esPista ? "Desplazar pista" : "Desplazar clip")
    }
    function moverCaliente(ms) {
        caliente = Math.max(0, Math.round(caliente + ms))
        let x = (caliente - desde) * pxMs
        if (x < 0 || x > zonaPistas.width * 0.92) desplazar(caliente - anchoMs * 0.1)
    }
    function costado(ms) {
        if (objetivo === "cabezal") { moverMarcador(ms); return }
        if (objetivo === "caliente") { moverCaliente(ms); return }
        if (indiceElegida < 0 || indiceElegida >= pistas.count) return
        if (pistas.get(indiceElegida).bloqueada) { avisarBloqueo(indiceElegida); return }
        moverYEscuchar(indiceElegida, pistas.get(indiceElegida).inicio + ms)
    }
    // Lleva el audio elegido a un momento exacto. No reproduce ni mueve el marcador, para poder repetirlo con otro audio
    function ubicar(ms, donde) {
        let i = indiceElegida
        if (i < 0 || i >= pistas.count) { decir("No hay ningún audio elegido"); return }
        let p = pistas.get(i)
        if (p.bloqueada) { avisarBloqueo(i); return }
        if (movida === p.pid) { escucharPronto.stop(); movida = 0 }     // lo que iba a sonar por moverlo con las flechas
        moverA(i, ms)
        let x = (ms - desde) * pxMs
        if (x < 0 || x > zonaPistas.width * 0.92) desplazar(ms - anchoMs * 0.1)
        decir((p.esPista ? "Pista" : p.titulo) + " en " + donde + (ms > 0 ? ", " + mmss(ms, 2) : ""))
    }
    // ↑ ↓: eligen de a un audio por vez (la pista está arriba de todo)
    function flecha(d) {
        if (pistas.count === 0) { if (d !== 0) pasarPista(d); return }
        let i = indiceElegida < 0 ? (d > 0 ? 0 : pistas.count - 1) : indiceElegida + d
        if (i < 0 || i >= pistas.count) { decir(d < 0 ? "Ya estás en el primero" : "Ya estás en el último"); return }
        seleccionar(pistas.get(i).pid)
        lista.positionViewAtIndex(i, ListView.Contain)
    }
    function pasarPista(d) {
        if (mandando) { avisar("Esperá a que termine de pasar el proyecto", true); return }
        if (pidiendoPistas) return
        if (Date.now() - pistasLeidas < 60000) { avanzarPista(d); return }
        pidiendoPistas = true
        avisar("Buscando las pistas de la PC…")
        pc.pedir("GET", "/mix/pistas", null, function (ok, datos, error) {
            r.pidiendoPistas = false
            if (!ok) {
                r.avisar(error === "No existe" ? "Falta actualizar wsrun en la PC a la versión 1.6" : "No se pudieron ver las pistas de la PC: " + error, true)
                return
            }
            let L = Array.isArray(datos) ? datos : []
            L.sort((a, b) => a.nombre.toLowerCase() < b.nombre.toLowerCase() ? -1 : 1)
            r.pistasPc = L
            r.pistasLeidas = L.length > 0 ? Date.now() : 0
            if (r.flechas) r.avanzarPista(d)
        })
    }
    // Título y formato: puede haber un mp3, un wav y un ogg con el mismo nombre
    function claveDe(titulo, archivo) { return String(titulo).replace(/\.[^.]*$/, "") + (/\.[^.]+$/.exec(archivo) || [""])[0].toLowerCase() }
    function avanzarPista(d) {
        let n = pistasPc.length
        if (n === 0) { avisar("No hay audios mp3, wav u ogg en la carpeta audio-mix/pistas de wsrun", true); return }
        let actual = pistaPedida !== "" ? claveDe(pistaPedida, pistaPedida) : hayPista ? claveDe(pistas.get(0).origen, pistas.get(0).origen) : ""
        let i = pistasPc.findIndex(a => claveDe(a.nombre, a.nombre) === actual)
        i = i < 0 ? (d > 0 ? 0 : n - 1) : (i + d + n) % n
        pistaPedida = pistasPc[i].nombre
        decir("Pista " + (i + 1) + " de " + n + ": " + sinExtension(pistaPedida))
        ponerPronto.restart()
    }
    // Si se pasan varias seguidas, solo se baja y se pone la última
    Timer { id: ponerPronto; interval: 450; onTriggered: r.buscarPista() }
    function buscarPista() {
        if (pistaPedida === "" || bajandoPista !== "") return
        let a = pistasPc.find(x => x.nombre === pistaPedida)
        if (!a) { pistaPedida = ""; return }
        let ruta = carpetaPistas + "/" + a.nombre
        if (u.fileExist(ruta) && red.bytes(ruta) === a.bytes) { cambiarPista(a.nombre); return }
        let para = proyecto
        bajandoPista = a.nombre
        pc.pedir("GET", "/mix/pista/" + a.nombre, { bajar: ruta, avance: p => r.progreso = "Bajando " + r.sinExtension(a.nombre) + ": " + Math.round(p * 100) + "%" },
            function (ok, d, error) {
                r.bajandoPista = ""
                if (!r.mandando) r.progreso = ""
                if (r.proyecto !== para) { r.pistaPedida = ""; return }
                if (r.pistaPedida !== a.nombre) { if (!ponerPronto.running) r.buscarPista(); return }
                if (ok) { r.cambiarPista(a.nombre); return }
                r.pistaPedida = ""
                r.pistasLeidas = 0          // puede haber cambiado la carpeta
                r.avisar("No se pudo bajar la pista: " + error, true)
            })
    }
    function cambiarPista(nombre) {
        pistaPedida = ""
        if (grabando || mandando || proyecto === "" || faltaParaOgg(nombre)) return
        let ruta = carpetaPistas + "/" + nombre
        let carpeta = carpetaDe(proyecto) + "/"
        let vieja = null
        if (hayPista) {
            let p = pistas.get(0)
            vieja = { pid: p.pid, titulo: p.titulo, archivo: p.archivo, volumen: p.volumen, callada: p.callada, sinGrafica: p.sinGrafica,
                      bloqueada: p.bloqueada, origen: p.origen, nombreFijo: p.nombreFijo }
            if (claveDe(vieja.origen, vieja.origen) === claveDe(nombre, nombre)) return       // se volvió a la que ya estaba
        }
        // La copia del proyecto se aprovecha si ya es la misma
        let ext = /\.[^.]+$/.exec(nombre)[0].toLowerCase()
        let base = limpiarNombre(sinExtension(nombre)) || "pista"
        let archivo = base + ext
        for (let i = 2; u.fileExist(carpeta + archivo) && red.bytes(carpeta + archivo) !== red.bytes(ruta); i++) archivo = base + " " + i + ext
        if (!u.fileExist(carpeta + archivo) && !u.cpFile(ruta, carpeta + archivo)) { avisar("No se pudo copiar la pista al proyecto", true); return }
        let seguir = sonando || sonarAlCargar !== 0
        motor.pausar()
        elegir(0)
        if (vieja) {
            motor.quitar(vieja.pid)
            pistas.remove(0)
        }
        let id = ponerPista(Object.assign({}, vieja || {}, {
            esPista: true, titulo: vieja && vieja.nombreFijo ? vieja.titulo : sinExtension(nombre), origen: nombre, archivo: archivo, inicio: 0 }))
        sonarAlCargar = seguir ? id : 0
        elegir(id)
        lista.positionViewAtBeginning()
        cambio()
        // La anterior se borra del proyecto solo si es una copia de las bajadas: así no se juntan
        if (guardarLocal() && vieja && vieja.archivo !== archivo && u.fileExist(carpetaPistas + "/" + vieja.archivo)
                && red.bytes(carpetaPistas + "/" + vieja.archivo) === red.bytes(carpeta + vieja.archivo)) {
            let usada = false
            for (let i = 0; i < pistas.count; i++) if (pistas.get(i).archivo === vieja.archivo) usada = true
            if (!usada) u.deleteFile(carpeta + vieja.archivo)
        }
    }
    function seguirSonando() {
        if (sonarAlCargar === 0) return
        sonarAlCargar = 0
        if (sonando || grabando) return
        let antes = puntoInicio
        tocar()
        puntoInicio = Math.min(antes, puntoInicio)
    }

    // ---------- Subir a la PC un audio de las descargas del celular ----------
    readonly property string carpetaDescargas: String(u.getPath(3)).replace(/\/Documents$/, "") + "/Download"
    property var descargas: []
    property string subiendo: ""        // ruta del que se está subiendo
    property string textoSubida: ""
    function leerDescargas() {
        let L = []
        let x = u.getFileList(carpetaDescargas, filtroAudios)
        for (let i = 0; i < x.length; i++) {
            let ruta = String(x[i])
            L.push({ ruta: ruta, nombre: ruta.slice(ruta.lastIndexOf("/") + 1) })
        }
        L.sort((a, b) => a.nombre.toLowerCase() < b.nombre.toLowerCase() ? -1 : 1)
        descargas = L
    }
    function subirAudio(ruta) {
        if (subiendo !== "") return
        let original = ruta.slice(ruta.lastIndexOf("/") + 1)
        let ext = /\.[^.]+$/.exec(original)[0].toLowerCase()
        let nombre = (limpiarNombre(sinExtension(original)) || "audio") + ext
        function fin(error, final) {
            r.subiendo = ""
            r.textoSubida = ""
            if (error !== "") { r.avisar("No se pudo subir: " + error, true); return }
            r.avisar("Subido a la PC: " + r.sinExtension(final))
            r.leerCelular()
            pAudios.pestana = 0
            if (r.panel === "subir") r.panel = "audios"
            r.pedirLista("/mix/audios", "audiosPc")
        }
        subiendo = ruta
        textoSubida = "Conectando…"
        // Si ya está en la PC, no se sube otra vez
        pc.pedir("GET", "/mix/audios", null, function (ok, hay, error) {
            if (!ok) { fin(error); return }
            for (let a of hay || []) if (a.nombre === nombre && a.bytes === r.red.bytes(ruta)) { r.copiarSubido(ruta, nombre); fin("", nombre); return }
            r.textoSubida = "Subiendo…"
            pc.pedir("PUT", "/mix/audio/" + nombre, { subir: ruta, avance: p => r.textoSubida = "Subiendo " + Math.round(p * 100) + "%" },
                function (ok, d, error) {
                    if (!ok || !d) { fin(error || "la PC no respondió bien"); return }
                    r.copiarSubido(ruta, d.nombre)
                    fin("", d.nombre)
                })
        })
    }
    // Ya está en el celular: no hace falta bajarlo para usarlo
    function copiarSubido(ruta, nombre) {
        if (!u.fileExist(carpetaAudios + "/" + nombre)) u.cpFile(ruta, carpetaAudios + "/" + nombre)
    }

    // ---------- Runik Linux: Descargas del celular por USB ----------
    property var audiosUsb: []
    property bool leyendoUsb: false
    property string errorUsb: ""
    property string trayendo: ""        // ruta en el celular del que se está trayendo
    property real parteUsb: 0
    property var traidos: ({})          // ruta en el celular|bytes|fecha -> copia en esta PC
    function claveUsb(a) { return a.remota + "|" + a.bytes + "|" + a.fecha }
    function leerUsb() {
        if (leyendoUsb) return
        leyendoUsb = true
        errorUsb = ""
        usb.listar(function (ok, L, error) {
            r.leyendoUsb = false
            r.audiosUsb = L
            r.errorUsb = ok ? "" : error
        })
    }
    function rutaUsb(a) {
        let x = a && a.remota ? traidos[claveUsb(a)] : undefined
        return x && u.fileExist(x) ? x : ""
    }
    function traerUsb(a, usar) {        // usar(ruta), con la copia ya en esta PC
        let ya = rutaUsb(a)
        if (ya !== "") { usar(ya); return }
        if (trayendo !== "") return
        if (!u.folderExist(carpetaAudios) && !u.mkdir(carpetaAudios)) { avisar("No se pudo crear la carpeta de audios", true); return }
        let ext = /\.[^.]+$/.exec(a.nombre)[0].toLowerCase()
        let base = limpiarNombre(sinExtension(a.nombre)) || "audio"
        let ruta = carpetaAudios + "/" + base + ext
        for (let i = 2; u.fileExist(ruta); i++) ruta = carpetaAudios + "/" + base + " " + i + ext
        trayendo = a.remota
        parteUsb = 0
        usb.traer(a, ruta, function (ok, error) {
            r.trayendo = ""
            if (!ok) { r.avisar("No se pudo traer del celular: " + error, true); return }
            let t = Object.assign({}, r.traidos)
            t[r.claveUsb(a)] = ruta
            r.traidos = t
            r.leerCelular()
            if (r.panel === "audios" && pAudios.pestana === 2) usar(ruta)
        }, b => r.parteUsb = a.bytes > 0 ? b / a.bytes : 0)
    }

    // ---------- Runik Linux: qué hacer con el audio creado ----------
    property string enviando: ""        // "", "wsrun" o "celular"
    property string textoEnvio: ""
    property string enWsrun: ""         // nombre con el que quedó
    property string enCelular: ""
    onMezclaChanged: {
        enWsrun = ""
        enCelular = ""
        if (mezcla !== "" && enLinux) usb.buscar(function () {})
    }
    function enviarAWsrun() {
        if (enviando !== "" || mezcla === "") return
        let ruta = mezcla
        enviando = "wsrun"
        textoEnvio = "Conectando…"
        pc.pedir("PUT", "/mix/descarga/" + ruta.slice(ruta.lastIndexOf("/") + 1), { subir: ruta, avance: p => r.textoEnvio = "Enviando " + Math.round(p * 100) + "%" },
            function (ok, d, error) {
                r.enviando = ""
                if (!ok || !d) {
                    r.avisar(error === "No existe" ? "Falta actualizar wsrun a la versión 1.9" : "No se pudo enviar a wsrun: " + (error || "no respondió bien"), true)
                    return
                }
                if (r.mezcla === ruta) r.enWsrun = d.nombre
                r.decir("Enviado a wsrun. Ya se puede escuchar en wsrungui")
            })
    }
    function guardarEnCelular() {
        if (enviando !== "" || mezcla === "") return
        let ruta = mezcla
        enviando = "celular"
        usb.guardar(ruta, function (ok, nombre, error) {
            r.enviando = ""
            if (!ok) { r.avisar("No se pudo guardar en el celular: " + error, true); return }
            if (r.mezcla === ruta) r.enCelular = nombre
            r.decir("Guardado en las Descargas del celular")
        })
    }

    function abrirAudios() {
        panel = "audios"
        leerCelular()
        pedirLista("/mix/audios", "audiosPc")
    }
    onPanelChanged: {
        if (enLinux && panel !== "") hablar(({ proyecto: "Menú del proyecto", nuevo: "Proyecto nuevo. Escribí el nombre", abrir: "Abrir proyecto", audios: "Audios", ajustes: "Ajustes",
                                               nombre: "Cambiar el nombre", track: "Crear track", microfono: "Elegir el micrófono" })[panel] || "")
        r.forceActiveFocus()            // que un campo ya cerrado no se quede con las teclas
        if (panel !== "audios") pararPrevia()
        alCambiarPanel()
    }
    function alCambiarPanel() {
        if (panel === "audios") {
            leerCelular()
            if (pAudios.pestana === 2) leerUsb()
            if (audiosPc.length === 0 && !pidiendo) pedirLista("/mix/audios", "audiosPc")
        } else if (panel === "subir") {
            leerDescargas()
        } else if (panel === "abrir") {
            proyectosCel = proyectosLocales()
            pedirLista("/mix/proyectos", "proyectosPc")
        } else if (panel === "microfono") {
            leerMicrofonos()
        } else if (panel === "nuevo") {
            cNombre.text = nombreLibre()
        } else if (panel === "nombre") {
            cTitulo.text = indiceElegida >= 0 ? pistas.get(indiceElegida).titulo : ""
            Qt.callLater(() => { cTitulo.forceActiveFocus(); cTitulo.selectAll() })      // ya con el panel a la vista
        } else if (panel === "track") {
        let k = track || {}
        tArchivo.text = k.archivo || proyecto
        tTitulo.text = k.titulo || proyecto
        tAutor.text = cfg.autor; tNumero.text = k.numero || ""; tAlbum.text = cfg.album; tGenero.text = cfg.genero
        tComentario.text = k.comentario || ""
    } else if (panel === "ajustes") {
            cLocal.text = servidorEnUso; cInternet.text = cfg.internet; cClave.text = claveEnUso; cAjuste.text = String(cfg.ajuste)
        }
    }

    function exportar(mp3) {
        panel = ""
        if (!motor || exportando || preparando()) return
        if (motor.duracion <= 0) { avisar("Todavía no hay nada para exportar", true); return }
        if (mp3 && !pluginAlMenos("1.4.0")) { actualizarPlugin("1.4.0", "crear el track en mp3"); return }
        if (sonando) motor.pausar()
        exportando = true
        mezclaMp3 = mp3 === true
        let d = new Date()
        motor.exportar(raiz + "/mezclas/" + proyecto + (mp3 ? Qt.formatDateTime(d, " yyyy-MM-dd HH-mm") + ".mp3" : ".wav"))
    }
    property bool mezclaMp3: false

    // ---------- Crear track: nombre del archivo y datos del mp3 ----------
    property var track: ({})            // {archivo, titulo, numero, comentario} del proyecto abierto
    function abrirTrack() {
        if (!motor || exportando || grabando) return
        if (motor.duracion <= 0) { avisar("Todavía no hay nada para el track", true); return }
        if (typeof motor.exportarMp3 !== "function") { actualizarPlugin("1.7.0", "ponerle nombre y datos al track"); return }
        panel = "track"
    }
    function crearTrack() {
        if (preparando()) return
        let archivo = limpiarNombre(String(tArchivo.text).trim().replace(/\.mp3$/i, ""))
        if (archivo === "") { avisar("Falta el nombre del archivo", true); return }
        track = { archivo: archivo, titulo: tTitulo.text.trim(), numero: tNumero.text.trim(), comentario: tComentario.text.trim() }
        cfg.autor = tAutor.text.trim(); cfg.album = tAlbum.text.trim(); cfg.genero = tGenero.text.trim()
        cambio()
        let ruta = raiz + "/mezclas/" + archivo + ".mp3"
        let datos = { autor: cfg.autor, titulo: track.titulo, numero: track.numero, album: cfg.album, genero: cfg.genero, comentario: track.comentario }
        panel = ""
        if (u.fileExist(ruta))
            pregunta = { texto: "Ya hay un track \"" + archivo + ".mp3\". ¿Reemplazarlo?", boton: "Reemplazar", si: () => r.exportarTrack(ruta, datos) }
        else exportarTrack(ruta, datos)
    }
    function exportarTrack(ruta, datos) {
        if (!motor || exportando) return
        if (sonando) motor.pausar()
        exportando = true
        mezclaMp3 = true
        motor.exportarMp3(ruta, datos)
    }
    function compartirMezcla() {
        let ok = false
        let mp3 = /\.mp3$/i.test(mezcla)
        try { ok = AndroidShare.compartirArchivo(mezcla, mp3 ? "audio/mpeg" : "audio/wav", mp3 ? "Compartir el track" : "Compartir la demo") } catch (e) {}
        if (!ok) avisar("No se pudo compartir la mezcla", true)
    }

    // Atrás: cierra lo que esté abierto; al salir no se pierde nada
    // Android a veces convierte el clic derecho del mouse en Atrás: ese no cuenta
    property real ultimoDerecho: 0
    function preguntarSalir() {
        pregunta = { texto: "¿Cerrar audio-mix y volver a Runik? El proyecto queda guardado.", boton: "Cerrar audio-mix", si: () => r.salir() }
    }
    function salir() {
        if (grabando) motor.detener()
        guardarLocal()
        try { accesibilidad.callar() } catch (e) {}
        salirConfirmado()
    }
    function pedirSalir(preguntar) {    // preguntar: con Escape. El Atrás de Android sale directamente
        if (preguntar !== true && Date.now() - ultimoDerecho < 600) return
        if ((preguntar === true || enLinux) && !pregunta && (grabando || esperandoMicrofono)) { grabarODetener(); return }
        if (pregunta) pregunta = null
        else if (opciones !== 0) opciones = 0
        else if (panel === "subir") panel = "audios"
        else if (panel !== "") panel = ""
        else if (mezcla !== "") mezcla = ""
        else if (elegida !== 0) elegir(0)
        else if (preguntar === true || enLinux) preguntarSalir()
        else salir()
    }
    function orientacion(o) {
        if (typeof dispositivo !== "undefined" && typeof dispositivo.orientacion === "function") dispositivo.orientacion(o)
    }
    Component.onCompleted: { orientacion("vertical"); r.forceActiveFocus(); Qt.callLater(cargarPlugin); tIconoEscritorio.start() }

    // ---------- Ícono en el escritorio de Android ----------
    // Cada vez que arranca la app revisa si ya hay un ícono de audio-mix en la pantalla
    // de inicio. Si no está (nunca se creó o lo borraron), pide crearlo con logo.png.
    // El ícono abre Runik actualizando la app desde GitHub (git=...).
    Timer {
        id: tIconoEscritorio
        interval: 3000
        repeat: false
        onTriggered: r.revisarIconoEscritorio()
    }
    function revisarIconoEscritorio() {
        if (Qt.platform.os !== "android") return
        try {
            if (typeof u.runikDesktopShortcutExists !== "function" || typeof u.createRunikDesktopShortcut !== "function") {
                console.log("audio-mix: esta versión de Runik no permite crear íconos de escritorio")
                return
            }
            if (u.runikDesktopShortcutExists("audio-mix")) return
            // Android lee el ícono mejor desde la carpeta interna de Runik: se copia ahí
            let origen = String(Qt.resolvedUrl("logo.png")).replace(/^file:\/\//, "")
            let icono = String(u.getPath(4)) + "/logo_audio-mix.png"
            if (!u.fileExist(origen) || !u.cpFile(origen, icono)) icono = origen
            u.createRunikDesktopShortcut("runik_audio-mix", "Audio Mix",
                                         "git=https://github.com/nextsigner/audio-mix", icono)
        } catch (e) {
            console.log("audio-mix: no se pudo revisar/crear el ícono: " + e)
        }
    }
    Component.onDestruction: if (motor) { if (grabando) motor.detener(); guardarLocal() }

    // ================= Interfaz =================
    Rectangle { anchors.fill: parent; color: "black" }

    Item {
        id: zona
        anchors.fill: parent
        anchors.topMargin: r.SafeArea.margins.top + r.m
        anchors.bottomMargin: r.SafeArea.margins.bottom + r.m
        anchors.leftMargin: r.SafeArea.margins.left + r.m
        anchors.rightMargin: r.SafeArea.margins.right + r.m

        // ----- Encabezado -----
        Column {
            id: cab
            width: parent.width
            spacing: r.m
            Row {
                width: parent.width
                spacing: r.m
                Boton { id: bMenu; texto: "☰"; descripcion: "Menú del proyecto"; enabled: r.motor !== null && !r.grabando; onClick: r.panel = "proyecto" }
                Text {
                    width: parent.width - bMenu.width - bAudios.width - bGuardar.width - bModo.width - r.m * 4
                    anchors.verticalCenter: parent.verticalCenter
                    text: r.proyecto !== "" ? r.proyecto : "audio-mix"
                    color: "white"; font.pixelSize: r.f * 1.1; font.bold: true
                    elide: Text.ElideRight
                    Accessible.name: "Proyecto " + text
                }
                Boton {
                    id: bAudios
                    texto: "Audios"; descripcion: "Audios de la PC y del celular"
                    enabled: r.motor !== null && !r.grabando
                    onClick: r.abrirAudios()
                }
                Boton {
                    id: bGuardar
                    texto: "Guardar"
                    descripcion: r.sinMandar ? "Hay cambios sin mandar a la PC" : "Todo está guardado en la PC"
                    propio: r.sinMandar
                    enabled: r.proyecto !== "" && !r.mandando && !r.grabando
                    onClick: r.mandarProyecto()
                }
                // Siempre a la vista: GUI simple o avanzada (lo mismo que Ctrl+A)
                Boton {
                    id: bModo
                    width: r.f * 3.6
                    texto: cfg.avanzado ? "Menos" : "Más"
                    propio: cfg.avanzado
                    descripcion: cfg.avanzado ? "Modo avanzado. Tocar para pasar al simple" : "Modo simple. Tocar para pasar al avanzado"
                    onClick: r.cambiarModo()
                }
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: r.avisoPlugin !== "" ? r.avisoPlugin : r.progreso !== "" ? r.progreso
                      : r.exportando ? (r.mezclaMp3 ? "Creando el track…" : "Exportando la mezcla…") : r.aviso !== "" ? r.aviso
                      : r.motor && r.motor.cargando > 0 ? "Cargando audios…"
                      : r.motor && r.motor.procesando > 0 ? "Aplicando efectos…" : ""
                color: r.progreso === "" && r.aviso !== "" && r.avisoMalo ? r.cRojo : r.cVerde
                font.pixelSize: r.f * 0.85; font.bold: true
                wrapMode: Text.Wrap
            }
            // Tiempo y zoom
            Row {
                width: parent.width
                spacing: r.m
                Text {
                    width: parent.width - bMenos.width - bTodo.width - bMas.width - r.m * 3
                    anchors.verticalCenter: parent.verticalCenter
                    text: r.mmss(r.pos, true)
                    color: r.grabando ? r.cRojo : r.cAmarillo
                    font.pixelSize: r.f * 2; font.bold: true
                    Accessible.name: "Marcador en " + text + " de " + r.mmss(r.motor ? r.motor.duracion : 0)
                }
                Boton { id: bMenos; texto: "−"; descripcion: "Alejar"; onClick: r.zoom(0.5) }
                Boton { id: bTodo; texto: "Todo"; descripcion: "Ver toda la canción"; onClick: r.verTodo() }
                Boton { id: bMas; texto: "+"; descripcion: "Acercar"; onClick: r.zoom(2) }
            }
        }

        // ----- Regla y pistas -----
        Item {
            id: zonaPistas
            anchors.top: cab.bottom
            anchors.topMargin: r.m
            anchors.bottom: abajo.top
            anchors.bottomMargin: r.m
            width: parent.width
            clip: true

            Item {
                id: regla
                width: parent.width
                height: r.f * 1.5
                readonly property real cada: {       // ms entre marcas, para que entren los números
                    let minimo = r.f * 4 / r.pxMs
                    for (let c of [1000, 2000, 5000, 10000, 15000, 30000, 60000, 120000, 300000]) if (c >= minimo) return c
                    return 600000
                }
                Repeater {
                    model: Math.ceil(regla.width / (regla.cada * r.pxMs)) + 1
                    Item {
                        readonly property real ms: (Math.floor(r.desde / regla.cada) + index) * regla.cada
                        x: (ms - r.desde) * r.pxMs
                        height: regla.height
                        Rectangle { width: 2; height: parent.height; color: "white" }
                        Text { x: r.m * 0.5; text: r.mmss(parent.ms); color: "white"; font.pixelSize: r.f * 0.8; font.bold: true; Accessible.ignored: true }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onWheel: (w) => r.ruedaZoom(w)
                    onPressed: (e) => r.irA(r.desde + e.x / r.pxMs)
                    onPositionChanged: (e) => r.irA(r.desde + Math.max(0, Math.min(width, e.x)) / r.pxMs)
                }
                Accessible.role: Accessible.Slider
                Accessible.name: "Marcador " + r.mmss(r.pos)
                Accessible.onIncreaseAction: r.irA(r.pos + 1000)
                Accessible.onDecreaseAction: r.irA(r.pos - 1000)
            }

            ListView {
                id: lista
                anchors.top: regla.bottom
                anchors.topMargin: r.m * 0.5
                anchors.bottom: parent.bottom
                width: parent.width
                clip: true
                spacing: r.m
                boundsBehavior: Flickable.StopAtBounds
                model: pistas
                header: Item {           // sin pista todavía
                    width: lista.width
                    height: !r.hayPista && r.proyecto !== "" ? bPoner.height + r.m : 0
                    visible: height > 0
                    Boton { id: bPoner; width: parent.width; propio: true; texto: "Elegir la pista"; onClick: r.abrirAudios() }
                }
                delegate: Item {
                    id: fila
                    readonly property bool esElegida: pid === r.elegida
                    width: lista.width
                    height: titulos.height + carril.height
                    Row {
                        id: titulos
                        width: parent.width
                        height: r.f * 2
                        spacing: r.m
                        Text {
                            width: parent.width - bCallar.width - r.m
                            anchors.verticalCenter: parent.verticalCenter
                            text: (esPista ? "PISTA: " : "") + titulo + (esPista && inicio === 0 ? "" : "  " + r.mmss(inicio, 2))
                            color: fila.esElegida || esPista ? r.cAmarillo : "white"
                            font.pixelSize: r.f * 0.9; font.bold: true
                            elide: Text.ElideRight
                            MouseArea { anchors.fill: parent; onClicked: if (!r.grabando) r.seleccionar(fila.esElegida ? 0 : pid) }
                            Accessible.role: Accessible.Button
                            Accessible.name: text + (callada ? ", callada" : "") + ". Tocar para ajustarla"
                            Accessible.onPressAction: if (!r.grabando) r.seleccionar(fila.esElegida ? 0 : pid)
                        }
                        // Opciones: engranaje del tamaño del candado. A media opacidad, el audio está callado
                        Item {
                            id: bCallar
                            width: r.f * 1.8
                            height: parent.height
                            Engranaje {
                                anchors.centerIn: parent
                                width: candado.lado; height: candado.lado
                                opacity: callada ? 0.5 : 1.0
                            }
                            MouseArea { anchors.fill: parent; enabled: !r.grabando; onClicked: r.abrirOpciones(index) }
                            Accessible.role: Accessible.Button
                            Accessible.name: "Opciones de " + titulo + (callada ? ", callada" : ", suena")
                            Accessible.onPressAction: if (!r.grabando) r.abrirOpciones(index)
                        }
                    }
                    Rectangle {
                        id: carril
                        anchors.top: titulos.bottom
                        width: parent.width
                        readonly property real alto: r.f * 3.6
                        height: sinGrafica ? alto * 0.3 : alto
                        color: "black"
                        border.color: "#707070"; border.width: 1
                        clip: true
                        // El audio dentro del carril
                        Rectangle {
                            x: (inicio - r.desde) * r.pxMs
                            width: Math.max(4, duracion * r.pxMs)
                            height: parent.height
                            visible: leida
                            // Sin gráfica: un rectángulo liso. La pista, siempre roja; las voces, cada una de su color
                            color: sinGrafica ? (esPista ? r.cPista : tinte)
                                   : fila.esElegida ? "#3a3500" : (esPista ? "#202020" : "#10281a")
                            border.color: fila.esElegida ? r.cAmarillo : "white"
                            border.width: fila.esElegida ? 4 : 2
                            radius: r.m * 0.4
                        }
                        Onda {
                            anchors.fill: parent
                            visible: !sinGrafica
                            motor: r.motor
                            pid: model.pid
                            inicio: model.inicio
                            duracion: model.duracion
                            corte: model.corte
                            volumen: model.volumen
                            desde: r.desde
                            pxMs: r.pxMs
                            revision: r.ondas
                            color: callada ? "#808080" : fila.esElegida ? r.cAmarillo : esPista ? "white" : r.cVerde
                        }
                        Text {
                            visible: !leida
                            anchors.centerIn: parent
                            text: duracion < 0 ? "No se pudo cargar" : "Cargando…"; color: "white"; font.pixelSize: Math.min(r.f * 0.8, carril.height * 0.8); font.bold: true
                        }
                        // Tocar: elige ese audio y mueve el marcador. Arrastrar: la voz elegida se mueve; si no, se desplaza todo
                        MouseArea {
                            anchors.fill: parent
                            property real x0: 0
                            property real valor0: 0
                            property bool mueve: false
                            property bool arrastra: false
                            property bool soloSonar: false      // clic derecho o Ctrl+clic: solo reproduce
                            property bool panea: false          // Ctrl+botón derecho: correr todo a los costados
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onWheel: (w) => r.ruedaZoom(w)
                            onPressed: (e) => {
                                x0 = e.x; arrastra = false
                                panea = e.button === Qt.RightButton && r.conCtrl(e)
                                if (panea) {
                                    r.ultimoDerecho = Date.now()
                                    valor0 = r.desde
                                    preventStealing = true
                                    return
                                }
                                soloSonar = e.button === Qt.RightButton || r.conCtrl(e)
                                if (e.button === Qt.RightButton) {       // desde el comienzo de este audio
                                    r.ultimoDerecho = Date.now()
                                    r.reproducirDesde(inicio)
                                }
                                if (soloSonar) return
                                let xa = (inicio - r.desde) * r.pxMs
                                mueve = fila.esElegida && !esPista && !bloqueada && !r.grabando && e.x >= xa - r.f && e.x <= xa + duracion * r.pxMs + r.f
                                valor0 = mueve ? inicio : r.desde
                            }
                            onPositionChanged: (e) => {
                                if (panea) { r.desplazar(valor0 - (e.x - x0) / r.pxMs); return }
                                if (soloSonar) return
                                if (!arrastra && Math.abs(e.x - x0) < r.f * 0.5) return
                                if (!arrastra) { arrastra = true; preventStealing = true; x0 = e.x }
                                let d = (e.x - x0) / r.pxMs
                                if (mueve) r.moverA(index, valor0 + d)
                                else if (!r.sonando) r.desplazar(valor0 - d)
                            }
                            onReleased: (e) => {
                                preventStealing = false
                                if (panea) { panea = false; r.ultimoDerecho = Date.now(); return }
                                if (soloSonar) {
                                    if (e.button !== Qt.RightButton) r.reproducirDesde(r.desde + e.x / r.pxMs)   // Ctrl+clic: desde ahí
                                    return
                                }
                                if (arrastra) {
                                    if (mueve && inicio !== valor0) {
                                        r.avisar(titulo + " movida de " + r.mmss(valor0, 2) + " a " + r.mmss(inicio, 2))
                                        r.escuchar(pid)
                                    }
                                    return
                                }
                                let ms = r.desde + e.x / r.pxMs
                                if (!r.grabando) r.seleccionar(ms >= inicio && ms <= inicio + duracion ? pid : 0)
                                r.irA(ms)
                            }
                            onCanceled: { preventStealing = false; panea = false }
                        }
                        // Candado, arriba a la derecha del audio (o de lo que se ve de él). Si el audio
                        // es muy corto va al lado, para no taparlo. Abierto: se puede correr. Cerrado: no
                        Item {
                            id: candado
                            readonly property real xa: (inicio - r.desde) * r.pxMs
                            readonly property real xb: xa + Math.max(4, duracion * r.pxMs)
                            readonly property real lado: Math.min(r.f * 1.2, carril.height)
                            visible: leida && xb > 0 && xa < carril.width
                            width: r.f * 1.8
                            height: Math.min(r.f * 1.8, carril.height)
                            x: Math.max(0, Math.min(carril.width - width, xb - xa < width * 2 ? xb : xb - width))
                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: Math.min(r.m * 0.4, parent.height - height)
                                y: Math.min(r.m * 0.4, parent.height - height)
                                width: candado.lado; height: candado.lado
                                radius: width * 0.2
                                color: "black"
                                border.color: bloqueada ? r.cAmarillo : "white"; border.width: 1
                                Rectangle {        // el arco: abierto, corrido hacia un costado
                                    x: parent.width * (bloqueada ? 0.32 : 0.52)
                                    y: parent.height * 0.14
                                    width: parent.width * 0.36; height: parent.height * 0.55
                                    radius: width / 2
                                    color: "transparent"
                                    border.color: bloqueada ? r.cAmarillo : "white"
                                    border.width: Math.max(1, parent.width * 0.09)
                                }
                                Rectangle {        // el cuerpo
                                    x: parent.width * 0.22; y: parent.height * 0.46
                                    width: parent.width * 0.56; height: parent.height * 0.38
                                    radius: parent.width * 0.06
                                    color: bloqueada ? r.cAmarillo : "white"
                                }
                            }
                            MouseArea { anchors.fill: parent; enabled: !r.grabando; onClicked: r.alternarBloqueo(index) }
                            Accessible.role: Accessible.Button
                            Accessible.name: "Candado de " + titulo + (bloqueada ? ", cerrado. Tocar para desbloquear" : ", abierto. Tocar para bloquear")
                            Accessible.onPressAction: r.alternarBloqueo(index)
                        }
                        // Flechas a los dos costados: las del teclado desplazan este audio. Bloqueado no se ven
                        Item {
                            id: puntas
                            anchors.fill: parent
                            visible: fila.esElegida && r.objetivo === "audio" && !bloqueada && !r.grabando && candado.visible
                            readonly property real tam: Math.min(r.f * 1.2, height)
                            readonly property real alto: Math.max(0, Math.min(height - tam, (height - tam) / 2 + r.f * 0.35))
                            Flecha {
                                width: puntas.tam; height: puntas.tam; y: puntas.alto
                                tono: r.cAmarillo
                                x: Math.max(0, candado.xa - width)
                            }
                            Flecha {
                                derecha: true
                                width: puntas.tam; height: puntas.tam; y: puntas.alto
                                tono: r.cAmarillo
                                x: {
                                    let t = Math.min(puntas.width - width, candado.xb)
                                    // Sin gráfica el carril es angosto: que no tape el candado
                                    if (!sinGrafica || t >= candado.x + candado.width || t + width <= candado.x) return t
                                    let d = candado.x + candado.width
                                    return d + width <= puntas.width ? d : candado.x - width
                                }
                            }
                        }
                    }
                }
                footer: Item {           // lo que se está grabando
                    width: lista.width
                    height: r.grabando ? r.f * 6 : 0
                    visible: r.grabando
                    onHeightChanged: if (height > 0) Qt.callLater(lista.positionViewAtEnd)
                    Text {
                        id: tGraba
                        y: r.m
                        text: "● GRABANDO desde " + r.mmss(fondoGraba.inicio)
                        color: r.cRojo; font.pixelSize: r.f * 0.9; font.bold: true
                    }
                    Rectangle {
                        id: fondoGraba
                        property int inicio: 0
                        Connections { target: r; function onGrabandoChanged() { if (r.grabando) fondoGraba.inicio = r.pos } }
                        anchors.top: tGraba.bottom
                        anchors.topMargin: r.m * 0.5
                        width: parent.width
                        height: r.f * 2.5
                        color: "black"; border.color: "#707070"; clip: true
                        Rectangle {
                            x: (parent.inicio - r.desde) * r.pxMs
                            width: Math.max(2, (r.pos - parent.inicio) * r.pxMs)
                            height: parent.height
                            color: "#501010"; border.color: r.cRojo; border.width: 2
                        }
                        Rectangle {        // volumen del micrófono
                            anchors.bottom: parent.bottom
                            height: parent.height * 0.3
                            width: parent.width * Math.sqrt(r.motor ? r.motor.nivel : 0)
                            color: r.motor && r.motor.nivel > 0.95 ? r.cRojo : r.cVerde
                        }
                    }
                }
            }

            // Cabezal caliente (Ctrl+clic): línea roja con un triángulo arriba
            Item {
                x: (r.caliente - r.desde) * r.pxMs
                width: 1; height: parent.height
                visible: r.caliente >= 0 && x > -r.f && x < parent.width + r.f
                z: 40
                Rectangle { x: -width / 2; width: Math.max(3, r.f * 0.15) * (r.objetivo === "caliente" ? 2 : 1); height: parent.height; color: r.cRojo }
                Rectangle {
                    x: -width / 2; y: -height / 2
                    width: r.f * 0.9; height: width; rotation: 45
                    color: r.cRojo
                }
                Flecha { visible: r.objetivo === "caliente" && !r.grabando; tono: r.cRojo; width: r.f * 1.2; height: width; x: -width - r.m * 0.6; y: (parent.height - height) / 2 }
                Flecha { visible: r.objetivo === "caliente" && !r.grabando; tono: r.cRojo; derecha: true; width: r.f * 1.2; height: width; x: r.m * 0.6; y: (parent.height - height) / 2 }
                Accessible.role: Accessible.StaticText
                Accessible.name: "Cabezal caliente en " + r.mmss(Math.max(0, r.caliente))
            }
            // Marcador de posición
            Rectangle {
                x: (r.pos - r.desde) * r.pxMs - width / 2
                width: Math.max(3, r.f * 0.15) * (r.objetivo === "cabezal" ? 2 : 1)     // más ancho: las flechas lo mueven a él
                height: parent.height
                color: r.grabando ? r.cRojo : r.cAmarillo
                visible: r.motor !== null && x > -width && x < parent.width
                Flecha { visible: r.objetivo === "cabezal" && !r.grabando; tono: r.cAmarillo; width: r.f * 1.2; height: width; x: -width - r.m * 0.4; y: (parent.height - height) / 2 }
                Flecha { visible: r.objetivo === "cabezal" && !r.grabando; tono: r.cAmarillo; derecha: true; width: r.f * 1.2; height: width; x: parent.width + r.m * 0.4; y: (parent.height - height) / 2 }
            }

            // Encima de todo el escenario (también donde no hay audios): Ctrl+rueda hace zoom y
            // Ctrl+botón derecho arrastrando lo corre a los costados. Lo demás pasa a lo de abajo.
            MouseArea {
                anchors.fill: parent
                z: 50
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property real x0: 0
                property real desde0: 0
                property bool panea: false
                onWheel: (w) => r.ruedaZoom(w)
                onPressed: (e) => {
                    if (!r.conCtrl(e)) { e.accepted = false; return }
                    if (e.button === Qt.LeftButton) {          // Ctrl+clic: pone o saca el cabezal caliente
                        r.alternarCaliente(r.desde + e.x / r.pxMs)
                        return
                    }
                    panea = true
                    r.ultimoDerecho = Date.now()
                    x0 = e.x; desde0 = r.desde
                    preventStealing = true
                }
                onPositionChanged: (e) => { if (panea) r.desplazar(desde0 - (e.x - x0) / r.pxMs) }
                onReleased: { panea = false; preventStealing = false; r.ultimoDerecho = Date.now() }
                onCanceled: { panea = false; preventStealing = false }
            }
        }

        // ----- Abajo: ajuste de la voz elegida y controles -----
        Column {
            id: abajo
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: r.m

            Rectangle {
                id: ajusteVoz
                readonly property var p: r.indiceElegida >= 0 && r.indiceElegida < pistas.count ? pistas.get(r.indiceElegida) : null
                visible: p !== null && !r.grabando
                width: parent.width
                height: colVoz.height + r.m * 2
                color: "black"; border.color: r.cAmarillo; border.width: 2; radius: r.m * 0.6
                Column {
                    id: colVoz
                    x: r.m; y: r.m
                    width: parent.width - r.m * 2
                    spacing: r.m
                    Etiqueta { text: ajusteVoz.p ? "Elegido: " + ajusteVoz.p.titulo : ""; color: r.cAmarillo; wrapMode: Text.NoWrap; elide: Text.ElideRight }
                }
            }
            // Una sola fila: cuánto antes escuchar el clip movido (ms), su volumen y el monitor de la voz
            Row {
                id: fila
                readonly property bool hayClip: ajusteVoz.visible
                readonly property bool conAjustes: !r.grabando && (cfg.avanzado || hayClip)    // ms y volumen
                readonly property real anchoMonitor: !cfg.avanzado ? 0 : r.monitoreando
                    ? bMonitor.width + bMonM.width + nivelMon.width + bMonP.width + r.m * 3
                    : bMonitor.width
                visible: cfg.avanzado || conAjustes
                width: parent.width
                spacing: r.m
                SpinBox {
                    id: spRetroceso
                    visible: cfg.avanzado && fila.conAjustes
                    width: r.f * 8; height: bMonitor.height
                    from: 50; to: 1000; stepSize: 50
                    value: cfg.retroceso
                    focusPolicy: Qt.NoFocus      // las flechas del teclado siguen moviendo el audio
                    onValueModified: { cfg.retroceso = value; if (typeof accesibilidad !== "undefined") accesibilidad.anunciar(value + " milisegundos") }
                    font.pixelSize: r.f; font.bold: true
                    leftPadding: r.f * 2.5; rightPadding: r.f * 2.5
                    contentItem: Text {
                        text: spRetroceso.value + "ms"
                        color: "white"; font.bold: true; font.pixelSize: r.f * 0.85
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: r.f * 0.5
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle { color: "black"; border.color: "white"; border.width: 2; radius: r.m * 0.6 }
                    down.indicator: Rectangle {
                        x: 0; width: r.f * 2.4; height: parent.height
                        color: spRetroceso.down.pressed ? "#404040" : "black"; border.color: "white"; border.width: 2; radius: r.m * 0.6
                        opacity: spRetroceso.value > spRetroceso.from ? 1 : 0.4
                        Text { anchors.centerIn: parent; text: "−"; color: "white"; font.pixelSize: r.f; font.bold: true }
                    }
                    up.indicator: Rectangle {
                        x: parent.width - width; width: r.f * 2.4; height: parent.height
                        color: spRetroceso.up.pressed ? "#404040" : "black"; border.color: "white"; border.width: 2; radius: r.m * 0.6
                        opacity: spRetroceso.value < spRetroceso.to ? 1 : 0.4
                        Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: r.f; font.bold: true }
                    }
                    Accessible.name: "Escuchar desde " + value + " milisegundos antes del audio movido"
                }
                Volumen {
                    visible: fila.conAjustes
                    activo: fila.hayClip
                    etiqueta: "🔊 "
                    width: fila.width - (spRetroceso.visible ? spRetroceso.width + r.m : 0) - (cfg.avanzado ? fila.anchoMonitor + r.m : 0)
                    indice: r.indiceElegida; valor: ajusteVoz.p ? ajusteVoz.p.volumen : 1
                }
                Boton {
                    id: bMonitor
                    visible: cfg.avanzado
                    width: fila.conAjustes ? r.f * 3.5 : r.monitoreando ? (fila.width - r.m * 3) * 0.4 : fila.width
                    texto: fila.conAjustes ? (r.monitoreando ? "🎧 sí" : "🎧") : (r.monitoreando ? "🎧 Monitor: sí" : "🎧 Monitor de la voz")
                    propio: r.monitoreando
                    enabled: r.motor !== null
                    descripcion: r.monitoreando ? "Apagar el monitor" : "Escuchar la voz del micrófono por los auriculares"
                    onClick: r.monitor()
                }
                Boton { id: bMonM; visible: r.monitoreando; width: r.f * 2.6; texto: "−"; descripcion: "Bajar el volumen del monitor"; onClick: r.volumenMonitor(-0.1) }
                Rectangle {
                    id: nivelMon
                    visible: r.monitoreando
                    width: fila.conAjustes ? r.f * 3.2 : fila.width - bMonitor.width - bMonM.width - bMonP.width - r.m * 3
                    height: bMonitor.height
                    color: "black"; border.color: "white"; border.width: 1; radius: r.m * 0.4
                    clip: true
                    Rectangle {        // lo que entra por el micrófono
                        anchors.bottom: parent.bottom
                        height: parent.height * 0.25
                        width: parent.width * Math.sqrt(r.motor ? r.motor.nivel : 0)
                        color: r.motor && r.motor.nivel > 0.95 ? r.cRojo : r.cVerde
                    }
                    Text {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                        text: Math.round(cfg.volMonitor * 100) + "%"
                        color: "white"; font.pixelSize: r.f * 0.9; font.bold: true
                        fontSizeMode: Text.HorizontalFit; minimumPixelSize: r.f * 0.5
                        Accessible.ignored: true
                    }
                }
                Boton { id: bMonP; visible: r.monitoreando; width: r.f * 2.6; texto: "+"; descripcion: "Subir el volumen del monitor"; onClick: r.volumenMonitor(0.1) }
            }
            // El micrófono con el que se graba y se monitorea
            Boton {
                visible: cfg.avanzado
                width: parent.width
                texto: "🎤 Micrófono: " + r.textoMicrofono
                descripcion: "Elegir el micrófono"
                enabled: r.motor !== null && !r.grabando
                onClick: r.abrirMicrofonos()
            }
            // Una sola fila: ⏮  -5 s  ▶/⏸  ● (o ■)  +5 s  Crear track
            Row {
                width: parent.width
                spacing: r.m
                enabled: r.motor !== null
                readonly property real a: width - r.m * 5
                readonly property bool libre: r.motor !== null && !r.grabando
                Boton { width: parent.a * 0.12; height: r.f * 3.2; texto: "⏮"; descripcion: "Ir al principio"; enabled: parent.libre; onClick: r.irA(0) }
                Boton { width: parent.a * 0.13; height: r.f * 3.2; texto: "-5 s"; descripcion: "Atrás 5 segundos"; enabled: parent.libre; onClick: r.irA(r.pos - 5000) }
                Boton {
                    width: parent.a * 0.15; height: r.f * 3.2
                    texto: r.sonando ? "⏸" : "▶"; tam: 1.6
                    descripcion: r.sonando ? "Pausa" : "Reproducir"
                    enabled: !r.grabando
                    onClick: r.tocar()
                }
                // Grabar: círculo rojo; grabando: cuadrado rojo (Ctrl+G hace lo mismo)
                Boton {
                    id: bGrabar
                    width: parent.a * 0.15; height: r.f * 3.2
                    texto: ""; rojo: true
                    descripcion: r.grabando ? "Terminar el clip" : "Grabar un clip desde " + r.mmss(r.inicioGrabar)
                    onClick: r.grabarODetener()
                    Rectangle {
                        anchors.centerIn: parent
                        width: bGrabar.height * 0.5; height: width
                        radius: r.grabando ? width * 0.12 : width / 2
                        color: r.cRojo
                    }
                    Accessible.name: r.grabando ? "Parar: terminar el clip" : "Grabar un clip desde " + r.mmss(r.inicioGrabar)
                }
                Boton { width: parent.a * 0.13; height: r.f * 3.2; texto: "+5 s"; descripcion: "Adelante 5 segundos"; enabled: parent.libre; onClick: r.irA(Math.min(r.pos + 5000, r.motor.duracion)) }
                Boton {
                    width: parent.a * 0.32; height: r.f * 3.2
                    texto: r.exportando ? "Creando…" : "Crear track"; propio: true
                    descripcion: "Unir todas las pistas en un solo audio mp3"
                    enabled: !r.grabando && !r.exportando && pistas.count > 0
                    onClick: r.abrirTrack()
                }
            }
        }
    }

    // ================= Opciones de un audio =================
    Panel {
        id: pOpciones
        readonly property int i: r.indiceOpciones
        readonly property var p: r.opciones !== 0 && i >= 0 && i < pistas.count ? pistas.get(i) : null
        visible: p !== null
        // Queda fijo arriba mientras se recorren los efectos
        cabecera: Boton {
            width: parent.width
            texto: cfg.soloClip ? "🎧 Escuchando: solo este" : "🎧 Escuchando: todo"
            propio: cfg.soloClip
            descripcion: cfg.soloClip ? "tocar para escuchar todo" : "tocar para escuchar solo este audio"
            onClick: r.alternarSolo()
        }
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: pOpciones.p ? pOpciones.p.titulo : ""; color: r.cAmarillo; font.pixelSize: r.f }
            Boton {
                width: parent.width
                texto: pOpciones.p && pOpciones.p.callada ? "Callada: hacer que suene" : "Suena: callar"
                rojo: pOpciones.p !== null && pOpciones.p.callada
                onClick: r.callar(pOpciones.i)
            }
            Row {
                width: parent.width
                spacing: r.m
                Boton { width: (parent.width - r.m) / 2; texto: "✂ Izquierda"; descripcion: "Borrar desde el comienzo hasta el marcador"; onClick: { let i = pOpciones.i; r.opciones = 0; r.pedirCortar(i, -1) } }
                Boton { width: (parent.width - r.m) / 2; texto: "✂ Derecha"; descripcion: "Borrar desde el marcador hasta el final"; onClick: { let i = pOpciones.i; r.opciones = 0; r.pedirCortar(i, 1) } }
            }
            Boton {
                visible: pOpciones.p !== null && (pOpciones.p.corte > 0 || pOpciones.p.largo > 0)
                width: parent.width; texto: "Recuperar lo borrado"
                onClick: { let i = pOpciones.i; r.opciones = 0; r.recuperar(i) }
            }
            Row {
                visible: pOpciones.p !== null && !pOpciones.p.esPista
                width: parent.width
                spacing: r.m
                Boton { width: (parent.width - r.m) / 2; texto: "⤒ Unir arriba"; descripcion: "Unir con el clip de arriba"; enabled: r.puedeUnir(pOpciones.i, -1); onClick: { let i = pOpciones.i; r.opciones = 0; r.pedirUnir(i, -1) } }
                Boton { width: (parent.width - r.m) / 2; texto: "⤓ Unir abajo"; descripcion: "Unir con el clip de abajo"; enabled: r.puedeUnir(pOpciones.i, 1); onClick: { let i = pOpciones.i; r.opciones = 0; r.pedirUnir(i, 1) } }
            }
            Boton { visible: pOpciones.p !== null && !pOpciones.p.esPista; width: parent.width; texto: "Duplicar abajo"; descripcion: "Copia el clip debajo, con sus efectos"; onClick: { let i = pOpciones.i; r.opciones = 0; r.duplicar(i) } }
            Boton { width: parent.width; texto: "Cambiar nombre"; onClick: { r.opciones = 0; r.panel = "nombre" } }
            // Ritmo (pista y clips): de -50 a 50
            Etiqueta {
                readonly property int v: pOpciones.p ? pOpciones.p.ritmo : 0
                text: "Ritmo (velocidad): " + (v === 0 ? "0, normal" : (v > 0 ? "+" : "−") + Math.abs(v))
            }
            Row {
                width: parent.width
                spacing: r.m * 0.5
                Repeater {
                    model: [-10, -1, 0, 1, 10]
                    Boton {
                        required property int modelData
                        readonly property int v: pOpciones.p ? pOpciones.p.ritmo : 0
                        width: (parent.width - r.m * 2) / 5
                        texto: modelData === 0 ? "0" : (modelData > 0 ? "+" : "−") + Math.abs(modelData)
                        propio: modelData === 0 && v === 0
                        enabled: modelData === 0 || (modelData < 0 ? v > -50 : v < 50)
                        descripcion: modelData === 0 ? "Ritmo normal" : (modelData > 0 ? "Más rápido, " : "Más lento, ") + Math.abs(modelData) + ". Está en " + r.textoRitmo(v)
                        onClick: r.ponerRitmo(pOpciones.i, modelData === 0 ? 0 : v + modelData)
                    }
                }
            }
            // Efectos (solo voces): 0 apagado, 1 suave … 5 fuerte
            Repeater {
                model: pOpciones.p !== null && !pOpciones.p.esPista ? r.efectos : []
                Column {
                    id: ef
                    required property string modelData
                    readonly property int nivel: pOpciones.p ? pOpciones.p[modelData] : 0
                    width: parent.width
                    spacing: r.m * 0.5
                    Etiqueta { text: r.nombresEfecto[ef.modelData] + ": " + (ef.nivel === 0 ? "no" : ef.nivel); Accessible.ignored: true }
                    Grid {          // el ambiente, además, tiene un lugar
                        visible: ef.modelData === "ambiente"
                        width: parent.width
                        columns: 2
                        spacing: r.m * 0.5
                        Repeater {
                            model: ef.modelData === "ambiente" ? r.lugares : []
                            Boton {
                                required property string modelData
                                readonly property bool es: ef.nivel > 0 && pOpciones.p !== null && pOpciones.p.lugar === modelData
                                width: (parent.width - r.m * 0.5) / 2
                                texto: r.nombresLugar[modelData]
                                propio: es
                                descripcion: "Ambiente" + (es ? ", elegido" : "")
                                onClick: r.ponerLugar(pOpciones.i, modelData)
                            }
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: r.m * 0.5
                        Repeater {
                            model: 6
                            Boton {
                                required property int index
                                width: (parent.width - r.m * 2.5) / 6
                                texto: index === 0 ? "No" : String(index)
                                propio: ef.nivel === index
                                descripcion: r.nombresEfecto[ef.modelData] + (index === 0 ? ": no" : " nivel " + index) + (ef.nivel === index ? ", elegido" : "")
                                onClick: r.ponerEfecto(pOpciones.i, ef.modelData, index)
                            }
                        }
                    }
                }
            }
            Volumen { indice: pOpciones.i; valor: pOpciones.p ? pOpciones.p.volumen : 1 }
            Row {
                visible: pOpciones.p !== null && !pOpciones.p.esPista
                width: parent.width
                spacing: r.m
                Boton { width: (parent.width - r.m) / 2; texto: "▲ Arriba"; descripcion: "Mover un lugar hacia arriba"; enabled: r.puedeMover(pOpciones.i, -1); onClick: r.reordenar(pOpciones.i, -1) }
                Boton { width: (parent.width - r.m) / 2; texto: "▼ Abajo"; descripcion: "Mover un lugar hacia abajo"; enabled: r.puedeMover(pOpciones.i, 1); onClick: r.reordenar(pOpciones.i, 1) }
            }
            Boton {
                readonly property bool sin: pOpciones.p !== null && pOpciones.p.sinGrafica
                width: parent.width
                texto: sin ? "Mostrar con gráfica" : "Mostrar sin gráfica"
                onClick: { r.verGrafica(pOpciones.i, sin); r.opciones = 0 }
            }
            Boton { width: parent.width; rojo: true; texto: "Eliminar"; onClick: { let i = pOpciones.i; r.opciones = 0; r.pedirBorrar(i) } }
            Boton { width: parent.width; propio: true; texto: "Cerrar"; onClick: r.opciones = 0 }
        }
    }

    Panel {
        visible: r.panel === "nombre"
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: "Nombre del audio. Vacío: vuelve al automático." }
            Campo { id: cTitulo; inputMethodHints: Qt.ImhNone; Accessible.name: "Nombre del audio"; onAccepted: bTitulo.click() }
            Boton { id: bTitulo; width: parent.width; propio: true; texto: "Guardar"; onClick: { r.panel = ""; r.cambiarNombre(r.indiceElegida, cTitulo.text) } }
            Boton { width: parent.width; texto: "Cancelar"; onClick: r.panel = "" }
        }
    }

    Panel {
        visible: r.panel === "track"
        Column {
            width: parent.width
            spacing: r.m * 0.6
            Etiqueta { text: "Crear track (mp3)"; color: r.cAmarillo; font.pixelSize: r.f }
            Etiqueta { text: "Nombre del archivo" }
            Campo { id: tArchivo; inputMethodHints: Qt.ImhNone; Accessible.name: "Nombre del archivo"; KeyNavigation.tab: tTitulo }
            Etiqueta { text: "Nombre de la pista (título)" }
            Campo { id: tTitulo; inputMethodHints: Qt.ImhNone; Accessible.name: "Nombre de la pista"; KeyNavigation.tab: tAutor }
            Etiqueta { text: "Autor" }
            Campo { id: tAutor; inputMethodHints: Qt.ImhNone; Accessible.name: "Autor"; KeyNavigation.tab: tNumero }
            Etiqueta { text: "Número de track" }
            Campo { id: tNumero; inputMethodHints: Qt.ImhDigitsOnly; Accessible.name: "Número de track"; KeyNavigation.tab: tAlbum }
            Etiqueta { text: "Álbum" }
            Campo { id: tAlbum; inputMethodHints: Qt.ImhNone; Accessible.name: "Álbum"; KeyNavigation.tab: tGenero }
            Etiqueta { text: "Género" }
            Campo { id: tGenero; inputMethodHints: Qt.ImhNone; Accessible.name: "Género"; KeyNavigation.tab: tComentario }
            Etiqueta { text: "Comentarios" }
            Campo { id: tComentario; inputMethodHints: Qt.ImhNone; Accessible.name: "Comentarios"; onAccepted: r.crearTrack() }
            Boton { width: parent.width; propio: true; texto: "Crear"; onClick: r.crearTrack() }
            Boton { width: parent.width; texto: "Cancelar"; onClick: r.panel = "" }
        }
    }

    // ================= Menú del proyecto =================
    Panel {
        visible: r.panel === "proyecto"
        Column {
            width: parent.width
            spacing: r.m
            Boton { width: parent.width; texto: "Nuevo proyecto"; onClick: r.panel = "nuevo" }
            Boton { width: parent.width; texto: "Abrir proyecto"; onClick: r.panel = "abrir" }
            Boton { width: parent.width; texto: "Audios"; onClick: r.abrirAudios() }
            Boton { width: parent.width; texto: "Exportar la demo"; descripcion: "Guarda la mezcla de todas las pistas"; enabled: !r.exportando; onClick: r.exportar(false) }
            Boton { width: parent.width; texto: "Ajustes"; onClick: r.panel = "ajustes" }
            Boton { visible: r.enLinux; width: parent.width; texto: "Voz: " + (cfg.voz ? "sí" : "no"); descripcion: "Que audio-mix diga los avisos y los botones"
                    onClick: { if (cfg.voz) { cfg.voz = false; accesibilidad.callar() } else { cfg.voz = true; r.hablar("Voz prendida") } } }
            Boton { width: parent.width; rojo: true; texto: "Salir de audio-mix"; onClick: { r.panel = ""; r.preguntarSalir() } }
            Boton { width: parent.width; texto: "Cerrar"; onClick: r.panel = "" }
        }
    }
    Panel {
        visible: r.panel === "nuevo"
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: "Nombre del proyecto nuevo" }
            Campo { id: cNombre; inputMethodHints: Qt.ImhNone; Accessible.name: "Nombre del proyecto"; onAccepted: r.nuevoProyecto(text) }
            Etiqueta { visible: r.aviso !== "" && r.avisoMalo; text: r.aviso; color: r.cRojo }
            Boton { width: parent.width; propio: true; texto: "Crear"; onClick: r.nuevoProyecto(cNombre.text) }
            Boton { width: parent.width; texto: "Abrir uno que ya existe"; onClick: r.panel = "abrir" }
            Boton { width: parent.width; texto: "Cancelar"; onClick: r.panel = "" }
        }
    }
    Panel {
        visible: r.mezcla !== "" && r.panel === ""
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: /\.mp3$/i.test(r.mezcla) ? "✔ Track creado (mp3). Quedó en " + (r.enLinux ? "esta PC:" : "el celular:") : "La demo se guardó en " + (r.enLinux ? "esta PC:" : "el celular:"); color: r.cVerde }
            Etiqueta { text: r.mezcla; color: r.cAmarillo }
            Boton { visible: !r.enLinux; width: parent.width; propio: true; texto: "Compartir"; onClick: r.compartirMezcla() }
            Boton {
                visible: r.enLinux
                width: parent.width; propio: true
                enabled: r.enviando === "" && r.enWsrun === ""
                texto: r.enviando === "wsrun" ? r.textoEnvio : r.enWsrun !== "" ? "✔ Enviado a wsrun" : "Enviar a wsrun"
                descripcion: "Para escucharlo en wsrungui desde el celular"
                onClick: r.enviarAWsrun()
            }
            Boton {
                visible: r.enLinux && usb.conectado
                width: parent.width; propio: true
                enabled: r.enviando === "" && r.enCelular === ""
                texto: r.enviando === "celular" ? "Guardando…" : r.enCelular !== "" ? "✔ Guardado en el celular" : "Guardar en Descargas del celular"
                descripcion: usb.modelo
                onClick: r.guardarEnCelular()
            }
            Etiqueta { visible: r.enLinux && !usb.conectado && !usb.ocupado; text: "Para guardarlo en el celular: " + usb.error }
            Boton { visible: r.enLinux && !usb.conectado; width: parent.width; enabled: !usb.ocupado; texto: usb.ocupado ? "Buscando el celular…" : "Buscar el celular"; onClick: usb.buscar(function () {}) }
            Etiqueta { visible: r.enLinux && r.aviso !== "" && r.avisoMalo; text: r.aviso; color: r.cRojo }
            Boton { width: parent.width; texto: "Cerrar"; onClick: r.mezcla = "" }
        }
    }
    Panel {
        visible: r.panel === "microfono"
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: "¿Con qué micrófono grabar?"; color: r.cAmarillo; font.pixelSize: r.f }
            Repeater {
                model: r.panel === "microfono" ? r.microfonos : []
                Boton {
                    required property var modelData
                    readonly property bool usado: modelData.clave === r.claveMicrofono
                    width: parent.width
                    texto: (usado ? "✔ " : "") + modelData.texto
                    propio: usado
                    descripcion: usado ? "Elegido" : "Usar este micrófono"
                    onClick: r.elegirMicrofono(modelData)
                }
            }
            Etiqueta { visible: r.microfonos.length === 0; text: r.enLinux ? "No se encontró ningún micrófono." : "Android no informó ningún micrófono." }
            Etiqueta {
                visible: r.enLinux && r.hayCelularUsb() && !r.microfonos.some(x => x.tipo === "celular")
                text: "Para usar el micrófono de un celular: activá la Depuración USB en las Opciones de desarrollador, enchufalo a la PC con el cable y tocá Actualizar la lista."
            }
            Boton {
                visible: r.enLinux && r.motor !== null && !r.hayCelularUsb()
                width: parent.width
                texto: "Usar el micrófono del celular por USB"
                descripcion: "Descarga la versión nueva del plugin de audio"
                onClick: { r.panel = ""; r.actualizarPlugin("1.15.0", "usar el micrófono del celular por USB") }
            }
            Etiqueta { visible: !r.enLinux; text: "Los de auriculares Bluetooth no aparecen: Android los usa en modo llamada, y la música sonaría como por teléfono." }
            Boton { width: parent.width; texto: "Actualizar la lista"; onClick: r.leerMicrofonos() }
            Boton { width: parent.width; texto: "Cerrar"; onClick: r.panel = "" }
        }
    }
    Panel {
        visible: r.panel === "ajustes"
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: "IP de la PC (en casa)" }
            Campo { id: cLocal; placeholderText: "192.168.1.12"; Accessible.name: "IP de la PC" }
            Etiqueta { text: "Dirección de ngrok (desde internet)" }
            Campo { id: cInternet; placeholderText: "https://….ngrok-free.dev"; Accessible.name: "Dirección de ngrok" }
            Etiqueta { text: "Clave de wsrun" }
            Campo { id: cClave; Accessible.name: "Clave de wsrun" }
            Etiqueta { text: "Adelantar siempre los clips nuevos (ms). Solo si quedan atrasadas, por ejemplo con auriculares Bluetooth." }
            Campo { id: cAjuste; inputMethodHints: Qt.ImhFormattedNumbersOnly; Accessible.name: "Milisegundos que se adelantan los clips nuevos" }
            Boton {
                width: parent.width; propio: true; texto: "Guardar"
                onClick: {
                    cfg.servidor = cLocal.text.trim(); cfg.internet = cInternet.text.trim(); cfg.clave = cClave.text.trim()
                    cfg.ajuste = Math.max(-2000, Math.min(2000, parseInt(cAjuste.text) || 0))
                    if (r.motor) r.motor.ajuste = cfg.ajuste
                    r.panel = ""
                    pc.conectado = false
                    pc.conectar(ok => r.avisar(ok ? "Conectado a " + pc.pc + (pc.porInternet ? " por internet" : "") : pc.error, !ok))
                }
            }
            Boton { width: parent.width; texto: "Cancelar"; onClick: r.panel = "" }
        }
    }

    // ================= Audios =================
    Pantalla {
        visible: r.panel === "subir"
        titulo: "Descargas del celular"
        onVolver: r.panel = "audios"
        modelo: r.descargas
        textoVacio: "No hay audios mp3, wav u ogg en " + r.carpetaDescargas
        fila: Rectangle {
            id: fd
            readonly property bool esta: r.subiendo === modelData.ruta
            width: ListView.view ? ListView.view.width : 100
            height: cd.height + r.m * 2
            color: "black"; border.color: esta ? r.cAmarillo : "white"; border.width: esta ? 3 : 1; radius: r.m * 0.5
            Column {
                id: cd
                x: r.m; y: r.m
                width: parent.width - r.m * 2
                spacing: r.m
                Etiqueta { text: modelData.nombre; wrapMode: Text.Wrap }
                Boton {
                    width: parent.width
                    propio: fd.esta
                    enabled: r.subiendo === "" || fd.esta
                    texto: fd.esta ? r.textoSubida : "⬆ Subir a la PC"
                    descripcion: modelData.nombre
                    onClick: r.subirAudio(modelData.ruta)
                }
            }
        }
    }
    Pantalla {
        id: pAudios
        botonArriba: r.enLinux ? (pestana === 2 ? (r.leyendoUsb ? "Buscando en el celular…" : "Actualizar la lista") : "") : pestana === 0 ? (r.subiendo !== "" ? r.textoSubida : "⬆ Subir uno de Descargas") : ""
        onArriba: if (r.enLinux) r.leerUsb(); else r.panel = "subir"
        visible: r.panel === "audios"
        titulo: "Audios"
        pestanas: r.enLinux ? ["En wsrun", "En esta PC", "Descargas del celular"] : ["En la PC", "En el celular"]
        textoVacio: pestana === 2 ? (r.leyendoUsb ? "Buscando en el celular…" : r.errorUsb !== "" ? r.errorUsb : "No hay audios mp3, wav u ogg en las Descargas del celular.")
                    : pestana === 1 && r.enLinux ? "No hay audios mp3, wav u ogg en esta PC."
                    : pestana === 1 ? "No hay audios mp3, wav u ogg en el celular."
                    : r.pidiendo ? "Conectando con la PC…" : r.errorLista !== "" ? r.errorLista : "No hay audios en la PC."
        modelo: pestana === 0 ? r.audiosPc : pestana === 2 ? r.audiosUsb : r.audiosCel
        onPestanaChanged: if (visible) { r.pararPrevia(); r.leerCelular(); if (pestana === 2) r.leerUsb(); if (pestana === 0) r.pedirLista("/mix/audios", "audiosPc") }
        fila: Rectangle {
            id: fa
            readonly property bool deUsb: modelData.remota !== undefined
            readonly property bool trayendo: deUsb && r.trayendo === modelData.remota
            readonly property string ruta: deUsb ? (r.traidos, r.rutaUsb(modelData)) : pAudios.pestana === 1 ? (modelData.ruta || "") : (r.audiosCel, r.rutaBajado(modelData.nombre))
            readonly property bool oida: ruta !== "" && ruta === r.oidaRuta
            readonly property bool bajando: pAudios.pestana === 0 && r.bajandoAudio === modelData.nombre
            width: ListView.view ? ListView.view.width : 100
            height: cf.height + r.m * 2
            color: "black"; border.color: oida ? r.cAmarillo : "white"; border.width: oida ? 3 : 1; radius: r.m * 0.5
            Column {
                id: cf
                x: r.m; y: r.m
                width: parent.width - r.m * 2
                spacing: r.m
                Etiqueta { text: r.sinExtension(modelData.nombre) + (modelData.subcarpeta ? "  (" + modelData.subcarpeta + ")" : ""); wrapMode: Text.Wrap }
                Row {
                    width: parent.width
                    spacing: r.m
                    Boton { id: bAtras; visible: fa.oida; texto: "-10 s"; descripcion: "Atrás 10 segundos"; enabled: !r.oidoLeyendo; onClick: r.saltarPrevia(-10000) }
                    Boton {
                        width: parent.width - (fa.oida ? bAtras.width + bAdelante.width + r.m * 2 : 0)
                        propio: fa.oida
                        enabled: !r.grabando && (fa.ruta !== "" || (fa.deUsb ? r.trayendo === "" : r.bajandoAudio === "")) && !(fa.oida && r.oidoLeyendo)
                        texto: fa.oida ? (r.oidoLeyendo ? "Cargando…" : (r.oyendo ? "⏸ " : "▶ ") + r.mmss(r.oido.posicion) + " / " + r.mmss(r.oido.duracion))
                               : fa.trayendo ? "Trayendo " + Math.round(r.parteUsb * 100) + "%" : "▶ Escuchar"
                        descripcion: (fa.oida ? (r.oyendo ? "Pausar " : "Seguir ") : "") + r.sinExtension(modelData.nombre)
                        onClick: if (fa.ruta !== "") r.previa(fa.ruta); else if (fa.deUsb) r.traerUsb(modelData, x => r.previa(x)); else r.bajarAudio(modelData.nombre, true)
                    }
                    Boton { id: bAdelante; visible: fa.oida; texto: "+10 s"; descripcion: "Adelante 10 segundos"; enabled: !r.oidoLeyendo; onClick: r.saltarPrevia(10000) }
                }
                Row {
                    visible: fa.ruta !== "" || fa.deUsb
                    enabled: fa.ruta !== "" || r.trayendo === ""
                    width: parent.width
                    spacing: r.m
                    Boton { width: (parent.width - r.m) / 2; propio: true; texto: "Usar de pista"; descripcion: r.sinExtension(modelData.nombre); onClick: if (fa.deUsb) r.traerUsb(modelData, x => r.usarComoPista(x)); else r.usarComoPista(fa.ruta) }
                    Boton { width: (parent.width - r.m) / 2; texto: "Poner de clip"; descripcion: "En " + r.mmss(r.pos) + ": " + r.sinExtension(modelData.nombre); onClick: if (fa.deUsb) r.traerUsb(modelData, x => r.usarAudio(x, false)); else r.usarAudio(fa.ruta, false) }
                }
                Boton {
                    visible: fa.ruta === "" && !fa.deUsb
                    width: parent.width
                    enabled: r.bajandoAudio === ""
                    texto: fa.bajando ? "Bajando " + Math.round(r.parteAudio * 100) + "%" : (r.enLinux ? "⬇ Bajar a esta PC" : "⬇ Bajar al celular")
                    descripcion: r.sinExtension(modelData.nombre)
                    onClick: r.bajarAudio(modelData.nombre, false)
                }
            }
        }
    }
    function usarComoPista(ruta) {
        if (!hayPista) { usarAudio(ruta, true); return }
        pregunta = { texto: "¿Cambiar la pista? Los clips quedan como están.", boton: "Cambiar", si: () => r.usarAudio(ruta, true) }
    }

    // ================= Abrir proyecto =================
    Pantalla {
        id: pAbrir
        visible: r.panel === "abrir"
        titulo: "Abrir proyecto"
        pestanas: r.enLinux ? ["En esta PC", "En wsrun"] : ["En el celular", "En la PC"]
        modelo: pestana === 0 ? r.proyectosCel.map(n => ({ nombre: n })) : r.proyectosPc
        textoVacio: pestana === 0 ? (r.enLinux ? "No hay proyectos en esta PC." : "No hay proyectos en el celular.")
                    : r.pidiendo ? "Conectando con la PC…" : r.errorLista !== "" ? r.errorLista : "No hay proyectos en la PC."
        fila: Boton {
            width: ListView.view ? ListView.view.width : 100
            texto: modelData.nombre
            enabled: !r.mandando
            propio: modelData.nombre === r.proyecto
            onClick: {
                if (pAbrir.pestana === 0) { r.abrirProyecto(modelData.nombre); return }
                let n = modelData.nombre
                if (r.proyectosCel.indexOf(n) < 0) { r.panel = ""; r.traerProyecto(n); return }
                r.pregunta = { texto: "\"" + n + "\" también está en el celular. ¿Reemplazarlo por el de la PC?", boton: "Reemplazar",
                               si: () => { r.panel = ""; r.traerProyecto(n) } }
            }
        }
    }

    // ================= Preguntas =================
    Panel {
        visible: r.pregunta !== null
        z: 120
        Column {
            width: parent.width
            spacing: r.m
            Etiqueta { text: r.pregunta ? r.pregunta.texto : ""; font.pixelSize: r.f; wrapMode: Text.Wrap }
            Boton { width: parent.width; rojo: true; marcado: r.marcada === 0; texto: r.pregunta ? r.pregunta.boton : ""; onClick: r.contestar(true) }
            Boton { visible: r.pregunta !== null && r.pregunta.boton2 !== undefined; width: parent.width; propio: true; marcado: r.marcada === 1 && r.respuestas.length === 3; texto: r.pregunta && r.pregunta.boton2 ? r.pregunta.boton2 : ""; onClick: r.contestar(2) }
            Boton { width: parent.width; marcado: r.marcada === r.respuestas.length - 1; texto: r.pregunta && r.pregunta.boton2 ? "Cancelar" : "No"; onClick: r.contestar(false) }
        }
    }

    // ================= Componentes =================
    component Boton: Rectangle {
        id: b
        property string texto: ""
        property string descripcion: ""
        property bool propio: false
        property bool rojo: false
        property real tam: 1
        property bool marcado: false        // elegido con las flechas (en las preguntas)
        signal click()
        width: Math.max(r.f * 2.4, t.implicitWidth + r.f * 1.2)
        height: r.f * 2.4
        radius: r.m * 0.6
        opacity: enabled ? 1 : 0.4
        color: ma.pressed ? "#404040" : (marcado ? "#303030" : "black")
        border.color: rojo ? r.cRojo : (propio ? r.cAmarillo : "white")
        border.width: marcado ? 5 : 2
        Text {
            id: t
            anchors.centerIn: parent
            width: Math.min(implicitWidth, b.width - r.m)
            text: b.texto
            color: b.rojo ? r.cRojo : (b.propio ? r.cAmarillo : "white")
            font.pixelSize: r.f * b.tam
            font.bold: true
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: r.f * 0.6
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            Accessible.ignored: true
        }
        MouseArea {
            id: ma; anchors.fill: parent; hoverEnabled: r.enLinux
            onClicked: { leer.stop(); b.click() }
            onContainsMouseChanged: if (r.enLinux) { if (containsMouse) leer.restart(); else leer.stop() }
        }
        // Runik Linux: con el mouse quieto sobre un botón, lo dice. Mientras suena la música, no
        Timer { id: leer; interval: 450; onTriggered: if (!r.sonando && !r.oyendo) r.hablar(b.Accessible.name) }
        Accessible.role: Accessible.Button
        Accessible.name: b.texto + (b.descripcion !== "" && b.descripcion !== b.texto ? ": " + b.descripcion : "")
        Accessible.onPressAction: if (b.enabled) b.click()
    }
    component Volumen: Row {
        id: vol
        property int indice: -1
        property real valor: 1
        property string etiqueta: "Volumen "
        property bool activo: true          // false: no hay ningún audio elegido
        width: parent ? parent.width : 100
        spacing: r.m
        Boton { id: bVolM; enabled: vol.activo; width: r.f * 3.5; texto: "−"; descripcion: "Bajar el volumen"; onClick: r.cambiarVolumen(vol.indice, vol.valor - 0.1) }
        Text {
            width: parent.width - bVolM.width - bVolP.width - r.m * 2
            anchors.verticalCenter: parent.verticalCenter
            horizontalAlignment: Text.AlignHCenter
            text: vol.activo ? vol.etiqueta + Math.round(vol.valor * 100) + "%" : vol.etiqueta + "elegí un audio"
            opacity: vol.activo ? 1 : 0.5
            color: "white"; font.pixelSize: r.f * 0.9; font.bold: true
            fontSizeMode: Text.HorizontalFit; minimumPixelSize: r.f * 0.5
        }
        Boton { id: bVolP; enabled: vol.activo; width: r.f * 3.5; texto: "+"; descripcion: "Subir el volumen"; onClick: r.cambiarVolumen(vol.indice, vol.valor + 0.1) }
    }
    component Etiqueta: Text {
        width: parent ? parent.width : 100
        color: "white"
        font.pixelSize: r.f * 0.85
        font.bold: true
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
    }
    component Campo: TextField {
        id: cp
        width: parent ? parent.width : 100
        color: "white"
        placeholderTextColor: "#909090"
        font.pixelSize: r.f
        font.bold: true
        inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhUrlCharactersOnly
        background: Rectangle { color: "black"; border.color: cp.activeFocus ? r.cAmarillo : "white"; border.width: 2; radius: r.m * 0.5 }
    }
    component Panel: Rectangle {
        default property alias contenido: caja.data
        property alias cabecera: arriba.data        // opcional: no se desplaza con lo demás
        readonly property real altoCabecera: arriba.childrenRect.height > 0 ? arriba.childrenRect.height + r.m : 0
        id: pnl
        anchors.fill: parent
        z: 100
        color: "#e0000000"
        MouseArea { anchors.fill: parent }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - r.m * 4, r.f * 28)
            height: Math.min(caja.childrenRect.height + pnl.altoCabecera + r.f * 2, parent.height - r.m * 4)
            color: "black"; border.color: "white"; border.width: 2; radius: r.m
            Item { id: arriba; x: r.f; y: r.f; width: parent.width - r.f * 2; height: childrenRect.height }
            Flickable {
                anchors.fill: parent
                anchors.margins: r.f
                anchors.topMargin: r.f + pnl.altoCabecera
                contentHeight: caja.childrenRect.height
                clip: true
                Item { id: caja; width: parent.width; height: childrenRect.height }
            }
        }
    }
    // Lista a pantalla completa con dos pestañas
    component Pantalla: Rectangle {
        id: pn
        property string titulo: ""
        property var pestanas: []
        property int pestana: 0
        property var modelo: []
        property string textoVacio: ""
        property string botonArriba: ""     // botón opcional sobre la lista
        signal arriba()
        signal volver()
        property alias fila: lv.delegate
        anchors.fill: parent
        z: 90
        color: "black"
        MouseArea { anchors.fill: parent }
        Item {
            anchors.fill: parent
            anchors.topMargin: r.SafeArea.margins.top + r.m
            anchors.bottomMargin: r.SafeArea.margins.bottom + r.m
            anchors.leftMargin: r.SafeArea.margins.left + r.m
            anchors.rightMargin: r.SafeArea.margins.right + r.m
            Row {
                id: c1
                width: parent.width
                spacing: r.m
                Text {
                    width: parent.width - bv.width - r.m
                    anchors.verticalCenter: parent.verticalCenter
                    text: pn.titulo; color: "white"; font.pixelSize: r.f * 1.2; font.bold: true
                    elide: Text.ElideRight
                }
                Boton { id: bv; texto: "Volver"; onClick: { r.panel = ""; pn.volver() } }
            }
            Row {
                id: c2
                anchors.top: c1.bottom; anchors.topMargin: r.m
                width: parent.width
                spacing: r.m
                Repeater {
                    model: pn.pestanas
                    Boton { width: (c2.width - r.m * (pn.pestanas.length - 1)) / pn.pestanas.length; texto: modelData; propio: pn.pestana === index; onClick: pn.pestana = index }
                }
            }
            Item {
                id: ca
                anchors.top: c2.bottom
                width: parent.width
                height: pn.botonArriba !== "" ? ba.height + r.m : 0
                visible: height > 0
                Boton { id: ba; y: r.m; width: parent.width; propio: true; texto: pn.botonArriba; onClick: pn.arriba() }
            }
            Text {
                id: c3
                anchors.top: ca.bottom
                width: parent.width
                topPadding: r.m
                height: visible ? contentHeight + r.m : 0
                visible: r.aviso !== "" && r.avisoMalo
                text: r.aviso; color: r.cRojo; font.pixelSize: r.f * 0.85; font.bold: true; wrapMode: Text.Wrap
            }
            ListView {
                id: lv
                anchors.top: c3.bottom; anchors.topMargin: r.m
                anchors.bottom: parent.bottom
                width: parent.width
                clip: true
                spacing: r.m
                model: pn.modelo
                Etiqueta { anchors.centerIn: parent; horizontalAlignment: Text.AlignHCenter; visible: lv.count === 0; text: pn.textoVacio; wrapMode: Text.Wrap }
            }
        }
    }
}
