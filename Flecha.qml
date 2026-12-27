import QtQuick

// Flecha hacia un costado: avisa que las flechas del teclado desplazan lo que está al lado.
// Con borde negro, para que se vea también encima de una onda o de un color.
Canvas {
    id: g
    property bool derecha: false
    property color tono: "white"
    onDerechaChanged: requestPaint()
    onTonoChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        let c = getContext("2d")
        c.reset()
        let b = Math.max(1.5, width * 0.12)     // el borde
        let punta = derecha ? width - b : b, base = derecha ? b : width - b
        c.beginPath()
        c.moveTo(punta, height / 2)
        c.lineTo(base, b)
        c.lineTo(base, height - b)
        c.closePath()
        c.lineJoin = "round"
        c.lineWidth = b * 2
        c.strokeStyle = "black"
        c.stroke()
        c.fillStyle = g.tono
        c.fill()
    }
}
