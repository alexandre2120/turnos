// Desenha o ícone do Turnos: três perfis (bolas coloridas) a revezar-se numa roda.
// Uso: swift icone.swift <pasta-de-saida>
// Gera Turnos.iconset/ (para o iconutil) e barra.png / barra@2x.png (ícone modelo da barra de menus).
import AppKit

let saida = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let fm = FileManager.default

let laranja = NSColor(red: 0.96, green: 0.50, blue: 0.24, alpha: 1)
let azul = NSColor(red: 0.27, green: 0.55, blue: 1.00, alpha: 1)
let verde = NSColor(red: 0.26, green: 0.80, blue: 0.50, alpha: 1)

func ponto(_ c: CGPoint, _ r: CGFloat, _ graus: CGFloat) -> CGPoint {
    let a = graus * .pi / 180
    return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
}

/// Arco com ponta de seta, no sentido dos ponteiros do relógio, de `de` a `ate` graus.
func seta(_ c: CGPoint, _ r: CGFloat, de: CGFloat, ate: CGFloat, largura: CGFloat, cor: NSColor) {
    let arco = NSBezierPath()
    arco.appendArc(withCenter: c, radius: r, startAngle: de, endAngle: ate, clockwise: true)
    arco.lineWidth = largura; arco.lineCapStyle = .round
    cor.setStroke(); arco.stroke()
    // ponta: triângulo tangente ao círculo no fim do arco
    let a = ate * .pi / 180
    let fim = ponto(c, r, ate)
    let tangente = CGPoint(x: sin(a), y: -cos(a))           // sentido horário
    let normal = CGPoint(x: cos(a), y: sin(a))
    let t = largura * 1.9, w = largura * 1.35
    let p = NSBezierPath()
    p.move(to: CGPoint(x: fim.x + tangente.x * t, y: fim.y + tangente.y * t))
    p.line(to: CGPoint(x: fim.x + normal.x * w, y: fim.y + normal.y * w))
    p.line(to: CGPoint(x: fim.x - normal.x * w, y: fim.y - normal.y * w))
    p.close(); cor.setFill(); p.fill()
}

func bola(_ c: CGPoint, _ r: CGFloat, _ cor: NSColor, destaque: Bool, lado: CGFloat) {
    let sombra = NSShadow()
    sombra.shadowColor = NSColor.black.withAlphaComponent(0.35)
    sombra.shadowBlurRadius = lado * 0.025; sombra.shadowOffset = NSSize(width: 0, height: -lado * 0.01)
    NSGraphicsContext.saveGraphicsState(); sombra.set()
    let forma = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    NSGradient(starting: cor.blended(withFraction: 0.30, of: .white)!, ending: cor.blended(withFraction: 0.12, of: .black)!)!
        .draw(in: forma, angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    if destaque {
        let anel = NSBezierPath(ovalIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r).insetBy(dx: -lado * 0.022, dy: -lado * 0.022))
        anel.lineWidth = lado * 0.016
        NSColor.white.withAlphaComponent(0.95).setStroke(); anel.stroke()
    }
}

func iconeApp(_ lado: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: lado, height: lado), flipped: false) { r in
        // Fundo: quadrado arredondado ao estilo macOS (área útil 824/1024)
        let caixa = r.insetBy(dx: lado * 0.098, dy: lado * 0.098)
        let fundo = NSBezierPath(roundedRect: caixa, xRadius: lado * 0.185, yRadius: lado * 0.185)
        NSGraphicsContext.saveGraphicsState()
        let s = NSShadow(); s.shadowColor = NSColor.black.withAlphaComponent(0.3)
        s.shadowBlurRadius = lado * 0.02; s.shadowOffset = NSSize(width: 0, height: -lado * 0.008); s.set()
        NSColor.black.setFill(); fundo.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: [NSColor(red: 0.16, green: 0.17, blue: 0.27, alpha: 1),
                            NSColor(red: 0.07, green: 0.08, blue: 0.13, alpha: 1)])!.draw(in: fundo, angle: -90)
        // brilho suave no topo
        NSGraphicsContext.saveGraphicsState(); fundo.addClip()
        NSGradient(starting: NSColor.white.withAlphaComponent(0.10), ending: .clear)!
            .draw(in: CGRect(x: caixa.minX, y: caixa.midY, width: caixa.width, height: caixa.height / 2), angle: -90)
        NSGraphicsContext.restoreGraphicsState()

        let c = CGPoint(x: r.midX, y: r.midY - lado * 0.005)
        let raio = lado * 0.235
        let angulos: [CGFloat] = [90, 330, 210]       // cima, direita-baixo, esquerda-baixo
        let rBola = lado * 0.098
        // setas entre bolas: o turno passa no sentido dos ponteiros do relógio
        // folga angular de cada bola (raio da bola visto do centro) + respiro; a seta acaba antes da ponta
        func meia(_ i: Int) -> CGFloat { asin((i == 0 ? rBola * 1.18 + lado * 0.022 : rBola) / raio) * 180 / .pi }
        let largura = lado * 0.022, ponta = largura * 1.9 / raio * 180 / .pi
        for i in 0..<3 {
            let j = (i + 1) % 3
            let de = angulos[i] - meia(i) - 9, ate = angulos[j] + meia(j) + 9 + ponta
            seta(c, raio, de: de, ate: ate, largura: largura, cor: NSColor.white.withAlphaComponent(0.6))
        }
        let cores = [laranja, azul, verde]
        for i in [2, 1, 0] {
            let p = ponto(c, raio, angulos[i])
            bola(p, i == 0 ? rBola * 1.18 : rBola, cores[i], destaque: i == 0, lado: lado)
        }
        return true
    }
}

func iconeBarra(_ lado: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: lado, height: lado), flipped: false) { r in
        let c = CGPoint(x: r.midX, y: r.midY)
        let raio = lado * 0.32
        let angulos: [CGFloat] = [90, 330, 210]
        for i in 0..<3 {
            let de = angulos[i] - 38, ate = angulos[(i + 1) % 3] + 38
            let arco = NSBezierPath()
            arco.appendArc(withCenter: c, radius: raio, startAngle: de, endAngle: ate, clockwise: true)
            arco.lineWidth = lado * 0.085; arco.lineCapStyle = .round
            NSColor.black.setStroke(); arco.stroke()
        }
        for (i, a) in angulos.enumerated() {
            let p = ponto(c, raio, a), rb = lado * (i == 0 ? 0.17 : 0.125)
            NSColor.black.setFill()
            NSBezierPath(ovalIn: CGRect(x: p.x - rb, y: p.y - rb, width: 2 * rb, height: 2 * rb)).fill()
        }
        return true
    }
}

func png(_ img: NSImage, _ px: Int, _ url: URL) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    img.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

let iconset = saida.appendingPathComponent("Turnos.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try png(iconeApp(CGFloat(s)), s, iconset.appendingPathComponent("icon_\(s)x\(s).png"))
    try png(iconeApp(CGFloat(s * 2)), s * 2, iconset.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
try png(iconeBarra(18), 18, saida.appendingPathComponent("barra.png"))
try png(iconeBarra(36), 36, saida.appendingPathComponent("barra@2x.png"))
print("ícones em \(saida.path)")
