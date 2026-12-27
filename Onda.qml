import QtQuick

// Dibujo de la onda de una pista, solo en la parte que se ve.
Canvas {
    id: o
    property var motor: null
    property int pid: 0
    property int inicio: 0          // ms del proyecto donde empieza el audio
    property int duracion: 0
    property int corte: 0           // ms borrados al comienzo del audio
    property real desde: 0          // ms del proyecto en el borde izquierdo
    property real pxMs: 0.05
    property color color: "white"
    property real volumen: 1
    property int revision: 0        // cambia cuando cambia el sonido

    onInicioChanged: requestPaint()
    onDuracionChanged: requestPaint()
    onCorteChanged: requestPaint()
    onDesdeChanged: requestPaint()
    onPxMsChanged: requestPaint()
    onColorChanged: requestPaint()
    onVolumenChanged: requestPaint()
    onPidChanged: requestPaint()
    onRevisionChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        let c = getContext("2d")
        c.reset()
        if (!motor || duracion <= 0 || width <= 0) return
        let x1 = Math.max(0, (inicio - desde) * pxMs)
        let x2 = Math.min(width, (inicio + duracion - desde) * pxMs)
        if (x2 <= x1) return
        let paso = 3
        // Alineado al audio, para que la onda no tiemble al desplazarse
        let m1 = desde + x1 / pxMs - inicio
        let msPaso = paso / pxMs
        let k = Math.floor(m1 / msPaso)
        let n = Math.ceil((x2 - x1) / paso) + 1
        let v = motor.onda(pid, corte + Math.round(k * msPaso), corte + Math.round((k + n) * msPaso), n)
        c.fillStyle = o.color
        let medio = height / 2
        for (let i = 0; i < v.length; i++) {
            let x = (inicio + (k + i) * msPaso - desde) * pxMs
            if (x < x1 - paso || x > x2) continue
            let h = Math.max(1, Math.min(1, v[i] * volumen) * (medio - 3))
            c.fillRect(x, medio - h, paso - 1, h * 2)
        }
    }
}
