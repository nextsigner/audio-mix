import QtQuick
import unik.Unik 1.0
import unik.UnikQProcess 1.0

// Runik Linux: la carpeta Descargas de un celular Android enchufado por USB, con adb.
// Hace un pedido por vez. adb corre sin pasar por textos de shell: los nombres van como argumentos.

Item {
    id: c
    property string preferido: ""       // número de serie, si hay varios celulares
    property string temporal: ""        // archivo donde queda lo que contesta adb
    property var bytesDe: null          // function(ruta) -> tamaño de un archivo de esta PC
    readonly property string carpeta: "/sdcard/Download"

    property string serie: ""           // el celular que se está usando ("" = ninguno)
    property string modelo: ""
    property string error: "Todavía no se buscó el celular"
    property bool ocupado: false
    readonly property bool conectado: serie !== ""

    property var cola: []
    property var actual: null           // {args, tope, fin, crece}
    property real ultimoTam: -1

    Unik { id: u }
    UnikQProcess {
        id: p
        onFinished: (codigo) => c.termino(codigo)
    }
    Timer {                             // sin respuesta (o, al traer un archivo, sin avance)
        id: tope
        onTriggered: { if (c.actual) c.actual.vencido = true; p.upkill() }
    }
    Timer {
        interval: 400; repeat: true
        running: c.actual !== null && c.actual.crece !== undefined
        onTriggered: {
            let b = c.bytesDe ? c.bytesDe(c.actual.crece) : -1
            if (b <= c.ultimoTam) return
            c.ultimoTam = b
            tope.restart()
            if (c.actual.avance) c.actual.avance(b)
        }
    }
    function adb(args, segundos, fin, crece, avance) {
        cola.push({ args: args, tope: segundos, fin: fin, crece: crece, avance: avance, vencido: false })
        seguir()
    }
    function seguir() {
        if (actual !== null || cola.length === 0) return
        ultimoTam = -1
        actual = cola.shift()
        ocupado = true
        tope.interval = actual.tope * 1000
        tope.restart()
        // La salida va a un archivo: así los acentos no se cortan por la mitad
        if (!p.iniciar("/bin/sh", ["-c", 'export LC_ALL=C.UTF-8; s=$1; shift; exec adb "$@" >"$s" 2>&1 </dev/null', "sh", temporal].concat(actual.args)))
            termino(127)
    }
    function termino(codigo) {
        let a = actual
        if (a === null) return
        tope.stop()
        let t = a.vencido ? "" : String(u.getFile(temporal))
        actual = null
        ocupado = cola.length > 0
        let e = ""
        if (a.vencido) e = "El celular no contesta"
        else if (codigo === 127) e = "Esta PC no tiene adb"
        else if (codigo !== 0) {
            e = /no space left/i.test(t) ? "El celular no tiene espacio"
              : /unauthorized/i.test(t) ? "Aceptá la depuración USB en el celular"
              : /not found|no devices|offline|closed|protocol fault/i.test(t) ? "Se desconectó el celular"
              : t.trim().split("\n").pop().slice(0, 160) || "adb falló"
        }
        a.fin(e === "", t, e)
        Qt.callLater(seguir)
    }
    // Para lo que interpreta el shell del celular
    function comillas(t) { return "'" + String(t).replace(/'/g, "'\\''") + "'" }

    // fin(ok, error)
    function buscar(fin) {
        adb(["devices", "-l"], 20, function (ok, t, e) {
            let L = [], motivo = ""
            for (let l of ok ? t.split("\n") : []) {
                let m = /^(\S+)\s+(device|unauthorized|offline|no permissions)\b(.*)$/.exec(l)
                if (!m) continue
                if (m[2] === "device") L.push({ serie: m[1], modelo: ((/model:(\S+)/.exec(m[3]) || ["", "celular"])[1]).replace(/_/g, " ") })
                else motivo = m[2] === "unauthorized" ? "Aceptá la depuración USB en el celular y volvé a buscar"
                            : m[2] === "offline" ? "El celular no contesta. Desenchufalo y volvé a enchufarlo"
                            : "Esta PC no tiene permiso para usar el celular"
            }
            let o = L.find(x => c.preferido !== "" && x.serie === c.preferido) || L[0]
            c.serie = o ? o.serie : ""
            c.modelo = o ? o.modelo : ""
            c.error = o ? "" : e || motivo || "No hay ningún celular enchufado con la depuración USB activada"
            fin(o !== undefined, c.error)
        })
    }
    // fin(ok, lista, error): [{nombre, remota, bytes, fecha, subcarpeta}], los más nuevos primero
    function listar(fin) {
        buscar(function (ok, e) {
            if (!ok) { fin(false, [], e); return }
            let d = c.carpeta + "/"
            c.adb(["-s", c.serie, "shell", "find " + d + " -maxdepth 3 -type f \\( -iname '*.mp3' -o -iname '*.wav' -o -iname '*.ogg' \\) -exec stat -c '%s %Y %n' {} + 2>/dev/null; [ -d " + d + " ]"], 40,
                function (ok, t, e) {
                    let L = []
                    for (let l of t.split("\n")) {
                        let m = /^(\d+) (\d+) (\/sdcard\/Download\/.+?)\r?$/.exec(l)
                        if (!m) continue
                        let ruta = m[3].replace(/\/{2,}/g, "/")
                        let partes = ruta.slice(d.length).split("/")
                        if (partes.some(x => x[0] === ".")) continue
                        let nombre = partes.pop()
                        L.push({ nombre: nombre, remota: ruta, bytes: Number(m[1]), fecha: Number(m[2]), subcarpeta: partes.join("/") })
                    }
                    L.sort((a, b) => b.fecha - a.fecha)
                    fin(ok, L, e)
                })
        })
    }
    // Trae un archivo con otro nombre y lo renombra al final: nunca queda uno a medias. fin(ok, error)
    function traer(a, destino, fin, avance) {
        let parte = destino + ".parte"
        adb(["-s", serie, "pull", a.remota, parte], 30, function (ok, t, e) {
            if (ok && c.bytesDe(parte) !== a.bytes) { ok = false; e = "El archivo llegó incompleto" }
            if (ok && !u.cpFile(parte, destino)) { ok = false; e = "No se pudo guardar en esta PC" }
            if (u.fileExist(parte)) u.deleteFile(parte)
            fin(ok, e)
        }, parte, avance)
    }
    // Guarda un archivo de esta PC en Descargas, sin reemplazar otro. fin(ok, nombre, error)
    function guardar(ruta, fin) {
        let original = ruta.slice(ruta.lastIndexOf("/") + 1)
        let punto = original.lastIndexOf(".")
        let base = original.slice(0, punto), ext = original.slice(punto)
        buscar(function (ok, e) {
            if (!ok) { fin(false, "", e); return }
            let s = c.serie
            c.adb(["-s", s, "shell", "mkdir -p " + c.carpeta + "; cd " + c.carpeta + " || exit 1; b=" + c.comillas(base) + "; x=" + c.comillas(ext)
                   + '; n="$b$x"; i=2; while [ -e "$n" ]; do n="$b $i$x"; i=$((i+1)); done; echo "LIBRE:$n"'], 20,
                function (ok, t, e) {
                    let m = /^LIBRE:(.+?)\r?$/m.exec(t)
                    if (!ok || !m) { fin(false, "", e || "No se pudo abrir la carpeta Descargas del celular"); return }
                    let remota = c.carpeta + "/" + m[1]
                    c.adb(["-s", s, "push", ruta, remota], 600, function (ok, t, e) {
                        if (!ok) { fin(false, "", e); return }
                        // Se comprueba el tamaño y se avisa a Android, para que aparezca en los reproductores
                        c.adb(["-s", s, "shell", "stat -c 'TAM:%s' " + c.comillas(remota) + "; am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "
                               + c.comillas("file://" + encodeURI(remota).replace(/#/g, "%23").replace(/\?/g, "%3F")) + " >/dev/null 2>&1; true"], 20,
                            function (ok, t, e) {
                                let k = /TAM:(\d+)/.exec(t)
                                if (ok && k && Number(k[1]) === c.bytesDe(ruta)) fin(true, m[1], "")
                                else fin(false, "", e || "El archivo no quedó completo en el celular")
                            })
                    })
                })
        })
    }
}
