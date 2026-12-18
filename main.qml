import QtQuick

// Lanzador mínimo (solo QtQuick, para que nunca falle).
// Carga AudioMix.qml. Si esa carga falla, Runik no se cierra:
// el error de QML se muestra acá y se puede copiar.

Window {
    id: w
    visible: true
    width: Qt.platform.os === 'android' ? Screen.width : 1280
    height: Qt.platform.os === 'android' ? Screen.height : 720
    color: "black"
    title: "audio-mix"

    property string errorCarga: ""
    property real fs: Math.max(12, Math.min(width, height) * 0.03)
    property var app: null
    property bool salidaConfirmada: false

    // Gesto / botón Atrás de Android: primero cierra los paneles abiertos de la app
    function atras() {
        if (app && typeof app.pedirSalir === "function") app.pedirSalir()
        else { salidaConfirmada = true; w.close() }
    }
    onClosing: (close) => {
        if (salidaConfirmada || errorCarga !== "" || !app || typeof app.pedirSalir !== "function") return
        close.accepted = false
        atras()
    }

    function mensajes() {
        try {
            let m = qmlErrorLogger.messages
            let L = []
            for (let i = Math.max(0, m.length - 60); i < m.length; i++) {
                let t = String(m[i])
                if (t.indexOf("Failed to start frame") < 0) L.push(t)
            }
            return L.join("\n")
        } catch (e) { return "(no hay registro de mensajes disponible)" }
    }

    function cargar() {
        errorCarga = ""
        if (app) { app.destroy(); app = null }
        let c = Qt.createComponent("AudioMix.qml")
        if (c.status === Component.Error) {
            errorCarga = "Error al compilar AudioMix.qml:\n\n" + c.errorString()
            return
        }
        if (c.status !== Component.Ready) {
            errorCarga = "AudioMix.qml no quedó lista (estado " + c.status + ")"
            return
        }
        let o = c.createObject(contenedor, { fs: Qt.binding(function() { return w.fs }) })
        if (o && typeof o.salirConfirmado !== "undefined")
            o.salirConfirmado.connect(function() { w.salidaConfirmada = true; w.close() })
        if (!o) {
            errorCarga = "Error al crear AudioMix.qml:\n\n" + c.errorString() + "\n\nMensajes:\n" + mensajes()
            return
        }
        app = o
    }

    Item {
        id: contenedor
        anchors.fill: parent
        focus: true
        // La tecla Atrás llega acá desde cualquier control de la app (sube por los padres)
        Keys.onPressed: (e) => { if (e.key === Qt.Key_Back) e.accepted = true }
        Keys.onReleased: (e) => { if (e.key === Qt.Key_Back) { e.accepted = true; w.atras() } }
    }

    Component.onCompleted: cargar()

    // ---------- Panel de error ----------
    Rectangle {
        visible: w.errorCarga !== ""
        anchors.fill: parent
        anchors.margins: w.fs
        anchors.topMargin: contenedor.SafeArea.margins.top + w.fs
        anchors.bottomMargin: contenedor.SafeArea.margins.bottom + w.fs
        z: 1000
        color: "black"
        border.color: "#ff6060"
        border.width: 2
        radius: w.fs * 0.5

        Column {
            id: cabErr
            x: w.fs; y: w.fs
            width: parent.width - w.fs * 2
            spacing: w.fs * 0.5
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                text: "⚠ La app no pudo cargar. Copiá este texto y pasáselo a Claude:"
                color: "white"
                font.pixelSize: w.fs * 0.9
                font.bold: true
            }
            Row {
                spacing: w.fs * 0.5
                Boton { fs: w.fs; texto: "Copiar"; onClick: { try { clipboard.setText(txtErr.text) } catch (e) {} ; txtErr.selectAll(); txtErr.copy() } }
                Boton { fs: w.fs; texto: "Reintentar"; onClick: { w.cargar() } }
                Boton { fs: w.fs; texto: "Salir"; onClick: Qt.quit() }
            }
        }
        Flickable {
            anchors.top: cabErr.bottom
            anchors.topMargin: w.fs * 0.5
            anchors.bottom: parent.bottom
            anchors.bottomMargin: w.fs
            x: w.fs
            width: parent.width - w.fs * 2
            contentHeight: txtErr.paintedHeight
            clip: true
            TextEdit {
                id: txtErr
                width: parent.width
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                color: "white"
                font.bold: true
                font.pixelSize: w.fs * 0.7
                text: w.errorCarga
            }
        }
    }

    component Boton: Rectangle {
        id: b
        property string texto: ""
        property real fs: 14
        signal click()
        width: t.implicitWidth + fs * 1.4
        height: fs * 2.2
        radius: height / 2
        color: ma.pressed ? "#3a4060" : "#2a3050"
        border.color: "#6070a0"
        Text { id: t; anchors.centerIn: parent; text: b.texto; color: "white"; font.pixelSize: b.fs * 0.8; Accessible.ignored: true }
        MouseArea { id: ma; anchors.fill: parent; onClicked: b.click() }
        Accessible.role: Accessible.Button
        Accessible.name: b.texto
        Accessible.onPressAction: b.click()
    }
}
