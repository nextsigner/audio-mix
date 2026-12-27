import QtQuick

// Engranaje de configuración, dibujado (los de las fuentes cambian según el celular).
Canvas {
    id: g
    property color tono: "white"
    onTonoChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        let c = getContext("2d")
        c.reset()
        let R = Math.min(width, height) / 2 - 0.5
        if (R <= 0) return
        c.translate(width / 2, height / 2)
        c.fillStyle = g.tono
        c.beginPath()
        let paso = Math.PI / 4                  // 8 dientes
        for (let i = 0; i < 8; i++) {
            let a = i * paso
            for (let p of [[-0.30, 0.72], [-0.19, 1], [0.19, 1], [0.30, 0.72]]) {
                let x = Math.cos(a + p[0] * paso) * R * p[1], y = Math.sin(a + p[0] * paso) * R * p[1]
                if (i === 0 && p[0] === -0.30) c.moveTo(x, y); else c.lineTo(x, y)
            }
        }
        c.closePath()
        c.fill()
        c.fillStyle = "black"                   // el agujero
        c.beginPath()
        c.arc(0, 0, R * 0.34, 0, Math.PI * 2)
        c.fill()
    }
}
