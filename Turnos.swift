// Turnos: várias contas do Claude Desktop e do Claude Code abertas ao mesmo tempo.
// Turnos: run several Claude Desktop and Claude Code accounts side by side on macOS.
// Cada perfil abre o Claude Desktop original (nunca alterado) com a sua própria pasta
// de dados (--user-data-dir) e a sua própria configuração do Claude Code (CLAUDE_CONFIG_DIR).
// Barra de menus, atalhos ⌃⌘1..9, atalhos na Dock e janelas lado a lado.

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI
import Combine

// MARK: - Língua (português se o Mac estiver em português, inglês nos outros casos)

let emPortugues = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("pt")
func L(_ pt: String, _ en: String) -> String { emPortugues ? pt : en }

// MARK: - Modelo

let claudeBundleID = "com.anthropic.claudefordesktop"

struct Perfil: Codable, Identifiable, Equatable {
    var id: String
    var nome: String
    var cor: Int
    var principal: Bool = false
}

let paleta: [(String, NSColor)] = [
    (L("Laranja", "Orange"), NSColor(red: 0.93, green: 0.45, blue: 0.20, alpha: 1)),
    (L("Azul", "Blue"), NSColor(red: 0.20, green: 0.48, blue: 0.95, alpha: 1)),
    (L("Verde", "Green"), NSColor(red: 0.20, green: 0.70, blue: 0.40, alpha: 1)),
    (L("Roxo", "Purple"), NSColor(red: 0.55, green: 0.35, blue: 0.90, alpha: 1)),
    (L("Rosa", "Pink"), NSColor(red: 0.92, green: 0.30, blue: 0.58, alpha: 1)),
    (L("Amarelo", "Yellow"), NSColor(red: 0.95, green: 0.75, blue: 0.15, alpha: 1)),
    (L("Turquesa", "Teal"), NSColor(red: 0.10, green: 0.70, blue: 0.75, alpha: 1)),
    (L("Vermelho", "Red"), NSColor(red: 0.88, green: 0.22, blue: 0.22, alpha: 1)),
    (L("Lima", "Lime"), NSColor(red: 0.60, green: 0.80, blue: 0.20, alpha: 1)),
    (L("Índigo", "Indigo"), NSColor(red: 0.30, green: 0.30, blue: 0.75, alpha: 1)),
    (L("Castanho", "Brown"), NSColor(red: 0.55, green: 0.38, blue: 0.25, alpha: 1)),
    (L("Grafite", "Graphite"), NSColor(red: 0.40, green: 0.42, blue: 0.46, alpha: 1)),
]

func corDe(_ i: Int) -> NSColor { paleta[((i % paleta.count) + paleta.count) % paleta.count].1 }

enum Pastas {
    static let base = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Turnos")
    static let ficheiro = base.appendingPathComponent("perfis.json")
    static func perfil(_ id: String) -> URL { base.appendingPathComponent("Perfis/\(id)") }
    static func desktop(_ id: String) -> URL { perfil(id).appendingPathComponent("desktop") }
    static func code(_ id: String) -> URL { perfil(id).appendingPathComponent("code") }
    static let atalhos = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Applications/Turnos")
    static let comando = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".local/bin/turnos-code")
}

final class Loja: ObservableObject {
    static let shared = Loja()
    @Published var perfis: [Perfil] = []

    init() {
        if let dados = try? Data(contentsOf: Pastas.ficheiro),
           let lidos = try? JSONDecoder().decode([Perfil].self, from: dados), !lidos.isEmpty {
            perfis = lidos
        } else {
            perfis = [Perfil(id: "principal", nome: L("Principal", "Main"), cor: 0, principal: true)]
            guardar()
        }
    }

    func guardar() {
        try? FileManager.default.createDirectory(at: Pastas.base, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(perfis).write(to: Pastas.ficheiro, options: .atomic)
        NotificationCenter.default.post(name: .perfisMudaram, object: nil)
    }

    func novo(nome: String, cor: Int) -> Perfil {
        var slug = nome.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }
            .reduce(into: "") { if !($1 == "-" && $0.hasSuffix("-")) { $0.append($1) } }
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if slug.isEmpty { slug = "profile" }
        var id = slug; var n = 2
        while perfis.contains(where: { $0.id == id }) { id = "\(slug)-\(n)"; n += 1 }
        let p = Perfil(id: id, nome: nome, cor: cor)
        perfis.append(p)
        try? FileManager.default.createDirectory(at: Pastas.desktop(id), withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: Pastas.code(id), withIntermediateDirectories: true)
        guardar()
        return p
    }

    /// Remove o perfil da lista e o atalho na Dock; os dados ficam na pasta (recuperáveis).
    func remover(_ p: Perfil) {
        guard !p.principal else { return }
        perfis.removeAll { $0.id == p.id }
        try? FileManager.default.removeItem(at: Pastas.atalhos.appendingPathComponent("\(p.nome).app"))
        guardar()
    }
}

extension Notification.Name { static let perfisMudaram = Notification.Name("perfisMudaram") }

// MARK: - Instâncias do Claude

enum Claude {
    static var app: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: claudeBundleID) }

    /// Argumentos de um processo (sysctl KERN_PROCARGS2).
    static func argumentos(_ pid: pid_t) -> [String] {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var tamanho = 0
        guard sysctl(&mib, 3, nil, &tamanho, nil, 0) == 0, tamanho > 0 else { return [] }
        var buf = [UInt8](repeating: 0, count: tamanho)
        guard sysctl(&mib, 3, &buf, &tamanho, nil, 0) == 0 else { return [] }
        let argc = buf.withUnsafeBytes { $0.load(as: Int32.self) }
        var i = MemoryLayout<Int32>.size
        while i < tamanho && buf[i] != 0 { i += 1 }      // caminho do executável
        while i < tamanho && buf[i] == 0 { i += 1 }      // preenchimento
        var args: [String] = []
        var inicio = i
        while i < tamanho && args.count < Int(argc) {
            if buf[i] == 0 {
                args.append(String(decoding: buf[inicio..<i], as: UTF8.self))
                inicio = i + 1
            }
            i += 1
        }
        return args
    }

    /// Instâncias a correr, por id de perfil ("principal" = sem --user-data-dir).
    static func aCorrer() -> [String: NSRunningApplication] {
        var r: [String: NSRunningApplication] = [:]
        let prefixo = Pastas.base.appendingPathComponent("Perfis").path + "/"
        for app in NSWorkspace.shared.runningApplications where app.bundleIdentifier == claudeBundleID {
            let args = argumentos(app.processIdentifier)
            if let a = args.first(where: { $0.hasPrefix("--user-data-dir=") }) {
                let caminho = String(a.dropFirst("--user-data-dir=".count))
                if caminho.hasPrefix(prefixo) {
                    let id = caminho.dropFirst(prefixo.count).split(separator: "/").first.map(String.init) ?? ""
                    r[id] = app
                }
            } else {
                r["principal"] = app
            }
        }
        return r
    }

    static func abrir(_ p: Perfil) {
        if let app = aCorrer()[p.id] {
            app.unhide()
            app.activate()
            return
        }
        guard let url = app else {
            alerta(L("O Claude Desktop não está instalado", "Claude Desktop is not installed"), L("Instala o Claude a partir do instalador oficial da Anthropic.", "Install Claude with Anthropic's official installer."))
            return
        }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        cfg.activates = true
        if !p.principal {
            try? FileManager.default.createDirectory(at: Pastas.desktop(p.id), withIntermediateDirectories: true)
            prepararCode(p)
            cfg.arguments = ["--user-data-dir=\(Pastas.desktop(p.id).path)"]
            var env = ProcessInfo.processInfo.environment
            env["CLAUDE_CONFIG_DIR"] = Pastas.code(p.id).path
            cfg.environment = env
        }
        NSWorkspace.shared.openApplication(at: url, configuration: cfg) { _, erro in
            if let erro { DispatchQueue.main.async { alerta(L("Não consegui abrir \(p.nome)", "Could not open \(p.nome)"), erro.localizedDescription) } }
        }
    }

    static func fechar(_ p: Perfil) { aCorrer()[p.id]?.terminate() }

    /// Prepara a pasta do Claude Code do perfil (ligações partilhadas e servidores MCP).
    static func prepararCode(_ p: Perfil) {
        guard !p.principal, FileManager.default.isExecutableFile(atPath: Pastas.comando.path) else { return }
        let t = Process()
        t.executableURL = Pastas.comando
        t.arguments = ["--prepare", p.id]
        try? t.run(); t.waitUntilExit()
    }
}

func alerta(_ titulo: String, _ texto: String) {
    let a = NSAlert(); a.messageText = titulo; a.informativeText = texto
    NSApp.activate(); a.runModal()
}

// MARK: - Janelas lado a lado (Acessibilidade)

enum Disposicao { case colunas, grelha, principalDoisTercos }

enum Arrumar {
    static func confiavel(pedir: Bool) -> Bool {
        let op = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: pedir] as CFDictionary
        return AXIsProcessTrustedWithOptions(op)
    }

    static func janela(_ pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        var valor: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &valor) == .success,
              let janelas = valor as? [AXUIElement] else { return nil }
        return janelas.first { j in
            var sub: CFTypeRef?
            AXUIElementCopyAttributeValue(j, kAXSubroleAttribute as CFString, &sub)
            return (sub as? String) == (kAXStandardWindowSubrole as String)
        } ?? janelas.first
    }

    static func colocar(_ j: AXUIElement, _ r: CGRect) {
        var pos = r.origin, tam = r.size
        if let v = AXValueCreate(.cgPoint, &pos) { AXUIElementSetAttributeValue(j, kAXPositionAttribute as CFString, v) }
        if let v = AXValueCreate(.cgSize, &tam) { AXUIElementSetAttributeValue(j, kAXSizeAttribute as CFString, v) }
        if let v = AXValueCreate(.cgPoint, &pos) { AXUIElementSetAttributeValue(j, kAXPositionAttribute as CFString, v) }
    }

    /// Retângulos em coordenadas de ecrã com origem no canto superior esquerdo (as da Acessibilidade).
    static func retangulos(_ n: Int, _ d: Disposicao, _ area: CGRect) -> [CGRect] {
        guard n > 0 else { return [] }
        let m: CGFloat = 6
        switch d {
        case .colunas:
            let w = area.width / CGFloat(n)
            return (0..<n).map { CGRect(x: area.minX + CGFloat($0) * w, y: area.minY, width: w, height: area.height).insetBy(dx: m, dy: m) }
        case .grelha:
            let cols = Int(ceil(sqrt(Double(n)))), linhas = Int(ceil(Double(n) / Double(cols)))
            let w = area.width / CGFloat(cols), h = area.height / CGFloat(linhas)
            return (0..<n).map { i in
                CGRect(x: area.minX + CGFloat(i % cols) * w, y: area.minY + CGFloat(i / cols) * h, width: w, height: h).insetBy(dx: m, dy: m)
            }
        case .principalDoisTercos:
            if n == 1 { return [area.insetBy(dx: m, dy: m)] }
            let w1 = area.width * 2 / 3, h = area.height / CGFloat(n - 1)
            var r = [CGRect(x: area.minX, y: area.minY, width: w1, height: area.height).insetBy(dx: m, dy: m)]
            for i in 0..<(n - 1) {
                r.append(CGRect(x: area.minX + w1, y: area.minY + CGFloat(i) * h, width: area.width - w1, height: h).insetBy(dx: m, dy: m))
            }
            return r
        }
    }

    /// Explica a permissão e abre o painel certo das Definições do Sistema.
    static func pedirAcessibilidade() {
        let a = NSAlert()
        a.messageText = L("O Turnos precisa de Acessibilidade para arrumar as janelas",
                          "Turnos needs Accessibility to arrange windows")
        a.informativeText = L("""
            1. Carrega em "Abrir Definições". Abre o painel certo: em Privacidade e segurança chama-se "Acessibilidade" ou, nas versões mais recentes do macOS, "Proteção do sistema e das apps" (System & App Protection Override).
            2. Procura o Turnos na lista e liga o interruptor.
            3. Se não estiver na lista, carrega em + por baixo da lista e escolhe Turnos em Aplicações.
            4. Se já estava ligado e continua a falhar, remove-o com − e volta a pô-lo (acontece depois de atualizar a app).
            Depois volta a carregar em Colunas, Grelha ou Principal a 2/3.
            """, """
            1. Click "Open Settings". It opens the right pane: in Privacy & Security it is called "Accessibility" or, on recent macOS versions, "System & App Protection Override".
            2. Find Turnos in the list and turn on its switch.
            3. If it is not in the list, click + below the list and choose Turnos in Applications.
            4. If it was already on and still fails, remove it with − and add it again (this happens after updating the app).
            Then click Columns, Grid or First at 2/3 again.
            """)
        a.addButton(withTitle: L("Abrir Definições", "Open Settings"))
        a.addButton(withTitle: L("Mostrar o Turnos no Finder", "Show Turnos in Finder"))
        a.addButton(withTitle: L("Cancelar", "Cancel"))
        NSApp.activate()
        switch a.runModal() {
        case .alertFirstButtonReturn:
            _ = confiavel(pedir: true)   // põe o Turnos na lista da Acessibilidade
            let u = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
            if let url = URL(string: u) { NSWorkspace.shared.open(url) }
        case .alertSecondButtonReturn:
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
        default: break
        }
    }

    static func lado(a d: Disposicao) {
        guard confiavel(pedir: false) else {
            pedirAcessibilidade()
            return
        }
        let correr = Claude.aCorrer()
        let ordem = Loja.shared.perfis.compactMap { p in correr[p.id].map { (p, $0) } }
        guard !ordem.isEmpty, let ecra = NSScreen.main, let primario = NSScreen.screens.first else { return }
        let v = ecra.visibleFrame
        let area = CGRect(x: v.minX, y: primario.frame.height - v.maxY, width: v.width, height: v.height)
        let rects = retangulos(ordem.count, d, area)
        for (i, (_, app)) in ordem.enumerated() {
            app.unhide()
            if let j = janela(app.processIdentifier) {
                AXUIElementSetAttributeValue(j, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                colocar(j, rects[i])
            }
        }
        ordem.first?.1.activate()
    }
}

// MARK: - Atalhos de teclado globais (⌃⌘1..9, sem permissões)

final class Atalhos {
    static let shared = Atalhos()
    private var refs: [EventHotKeyRef?] = []
    private let teclas = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                          kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]

    func registar() {
        var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, evento, _ in
            var hk = EventHotKeyID()
            GetEventParameter(evento, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let i = Int(hk.id) - 1
            DispatchQueue.main.async {
                let perfis = Loja.shared.perfis
                if i >= 0 && i < perfis.count { Claude.abrir(perfis[i]) }
            }
            return noErr
        }, 1, &tipo, nil, nil)
        for (i, tecla) in teclas.enumerated() {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x5455524E), id: UInt32(i + 1)) // 'TURN'
            RegisterEventHotKey(UInt32(tecla), UInt32(cmdKey | controlKey), id, GetApplicationEventTarget(), 0, &ref)
            refs.append(ref)
        }
    }
}

// MARK: - Atalhos na Dock (uma pequena app por perfil, com ícone na cor do perfil)

enum Dock {
    static func icone(_ p: Perfil, lado: CGFloat) -> NSImage {
        NSImage(size: NSSize(width: lado, height: lado), flipped: false) { r in
            let caixa = r.insetBy(dx: lado * 0.1, dy: lado * 0.1)
            let forma = NSBezierPath(roundedRect: caixa, xRadius: lado * 0.18, yRadius: lado * 0.18)
            let cor = corDe(p.cor)
            NSGradient(starting: cor.blended(withFraction: 0.25, of: .white)!, ending: cor.blended(withFraction: 0.2, of: .black)!)?
                .draw(in: forma, angle: -90)
            let letra = String(p.nome.prefix(1)).uppercased() as NSString
            let fonte = NSFont.systemFont(ofSize: lado * 0.46, weight: .semibold)
            let attrs: [NSAttributedString.Key: Any] = [.font: fonte, .foregroundColor: NSColor.white]
            let t = letra.size(withAttributes: attrs)
            letra.draw(at: NSPoint(x: r.midX - t.width / 2, y: r.midY - t.height / 2 + lado * 0.01), withAttributes: attrs)
            return true
        }
    }

    static func png(_ img: NSImage, _ px: Int) -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = NSSize(width: px, height: px)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        img.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }

    @discardableResult
    static func criarAtalho(_ p: Perfil) -> URL? {
        let fm = FileManager.default
        let app = Pastas.atalhos.appendingPathComponent("\(p.nome).app")
        try? fm.removeItem(at: app)
        let macos = app.appendingPathComponent("Contents/MacOS"), res = app.appendingPathComponent("Contents/Resources")
        do {
            try fm.createDirectory(at: macos, withIntermediateDirectories: true)
            try fm.createDirectory(at: res, withIntermediateDirectories: true)
            let script = "#!/bin/sh\nexec /usr/bin/open -g \"turnos://abrir/\(p.id)\"\n"
            let exe = macos.appendingPathComponent("abrir")
            try script.write(to: exe, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exe.path)
            let plist: [String: Any] = [
                "CFBundleExecutable": "abrir", "CFBundleIdentifier": "\(Bundle.main.bundleIdentifier ?? "turnos").shortcut.\(p.id)",
                "CFBundleName": p.nome, "CFBundleDisplayName": p.nome, "CFBundlePackageType": "APPL",
                "CFBundleIconFile": "Icone", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
                "LSUIElement": false,
            ]
            try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
                .write(to: app.appendingPathComponent("Contents/Info.plist"))
            // Ícone .icns pelo iconutil
            let tmp = fm.temporaryDirectory.appendingPathComponent("turnos-\(p.id).iconset")
            try? fm.removeItem(at: tmp)
            try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
            let img = icone(p, lado: 1024)
            for s in [16, 32, 128, 256, 512] {
                try png(img, s)?.write(to: tmp.appendingPathComponent("icon_\(s)x\(s).png"))
                try png(img, s * 2)?.write(to: tmp.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
            }
            correr("/usr/bin/iconutil", ["-c", "icns", tmp.path, "-o", res.appendingPathComponent("Icone.icns").path])
            try? fm.removeItem(at: tmp)
            correr("/usr/bin/codesign", ["--force", "--sign", "-", app.path])
            NSWorkspace.shared.noteFileSystemChanged(app.path)
            return app
        } catch {
            alerta(L("Não consegui criar o atalho", "Could not create the shortcut"), error.localizedDescription)
            return nil
        }
    }

    /// Acrescenta o atalho à Dock (só quando o utilizador carrega no botão).
    static func porNaDock(_ p: Perfil) {
        guard let app = criarAtalho(p) else { return }
        let atuais = (UserDefaults(suiteName: "com.apple.dock")?.array(forKey: "persistent-apps") as? [[String: Any]]) ?? []
        let jaLa = atuais.contains { (($0["tile-data"] as? [String: Any])?["file-data"] as? [String: Any])?["_CFURLString"] as? String == app.absoluteString }
        if jaLa { return }
        let entrada = "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>\(app.absoluteString)</string><key>_CFURLStringType</key><integer>15</integer></dict></dict></dict>"
        correr("/usr/bin/defaults", ["write", "com.apple.dock", "persistent-apps", "-array-add", entrada])
        correr("/usr/bin/killall", ["Dock"])
    }

    static func correr(_ exe: String, _ args: [String]) {
        let t = Process(); t.executableURL = URL(fileURLWithPath: exe); t.arguments = args
        try? t.run(); t.waitUntilExit()
    }
}

// MARK: - Janela de gestão (SwiftUI)

struct BolaCor: View {
    let cor: Int
    var body: some View {
        Image(nsImage: NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            corDe(cor).setFill(); NSBezierPath(ovalIn: r).fill(); return true
        })
    }
}

struct LinhaPerfil: View {
    @ObservedObject var loja = Loja.shared
    let indice: Int
    let aCorrer: Bool

    var body: some View {
        let p = loja.perfis[indice]
        HStack(spacing: 10) {
            Menu {
                ForEach(paleta.indices, id: \.self) { i in
                    Button(paleta[i].0) { loja.perfis[indice].cor = i; loja.guardar() }
                }
            } label: { BolaCor(cor: p.cor) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 18)

            if p.principal {
                Text(p.nome).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(L("Nome", "Name"), text: Binding(get: { loja.perfis[indice].nome },
                                                 set: { loja.perfis[indice].nome = $0 }))
                    .textFieldStyle(.plain).onSubmit { loja.guardar() }
            }
            Text(indice < 9 ? "⌃⌘\(indice + 1)" : "").font(.caption).foregroundStyle(.secondary).frame(width: 34)
            Text(aCorrer ? L("aberto", "open") : "").font(.caption).foregroundStyle(.green).frame(width: 50)
            Button(aCorrer ? L("Mostrar", "Show") : L("Abrir", "Open")) { Claude.abrir(p) }
            Menu {
                Button(L("Pôr na Dock", "Add to Dock")) { Dock.porNaDock(p) }
                Button(L("Criar atalho em ~/Applications/Turnos", "Create shortcut in ~/Applications/Turnos")) {
                    if let u = Dock.criarAtalho(p) { NSWorkspace.shared.activateFileViewerSelecting([u]) }
                }
                Button(L("Copiar comando do Claude Code", "Copy Claude Code command")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("turnos-code \(p.id)", forType: .string)
                }
                if !p.principal {
                    Button(L("Mostrar pasta de dados", "Show data folder")) { NSWorkspace.shared.activateFileViewerSelecting([Pastas.perfil(p.id)]) }
                }
                if aCorrer { Button(L("Fechar este Claude", "Quit this Claude")) { Claude.fechar(p) } }
                if !p.principal {
                    Divider()
                    Button(L("Remover perfil (os dados ficam)", "Remove profile (data is kept)")) { loja.remover(p) }
                }
            } label: { Image(systemName: "ellipsis.circle") }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 24)
        }
        .padding(.vertical, 4)
    }
}

struct Gestor: View {
    @ObservedObject var loja = Loja.shared
    @State private var correr: Set<String> = []
    @State private var novoNome = ""
    @State private var novaCor = 1
    let relogio = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Perfis", "Profiles")).font(.title2.weight(.semibold))
            Text(L("Cada perfil é uma conta do Claude com sessão, conversas e configuração do Claude Code próprias.", "Each profile is a Claude account with its own sign-in, chats and Claude Code settings."))
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(loja.perfis.indices, id: \.self) { i in
                    LinhaPerfil(indice: i, aCorrer: correr.contains(loja.perfis[i].id))
                    if i < loja.perfis.count - 1 { Divider() }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))

            HStack(spacing: 10) {
                Menu {
                    ForEach(paleta.indices, id: \.self) { i in Button(paleta[i].0) { novaCor = i } }
                } label: { BolaCor(cor: novaCor) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 18)
                TextField(L("Novo perfil (ex.: Trabalho, Cliente)", "New profile (e.g. Work, Client)"), text: $novoNome)
                    .textFieldStyle(.roundedBorder).onSubmit(criar)
                Button(L("Criar", "Create"), action: criar).disabled(novoNome.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            HStack {
                Text(L("Lado a lado:", "Side by side:")).foregroundStyle(.secondary)
                Button(L("Colunas", "Columns")) { Arrumar.lado(a: .colunas) }
                Button(L("Grelha", "Grid")) { Arrumar.lado(a: .grelha) }
                Button(L("Principal a 2/3", "First at 2/3")) { Arrumar.lado(a: .principalDoisTercos) }
                Spacer()
            }
            Text(L("Para entrar numa conta nova: abre o perfil, carrega em entrar e termina no navegador. O Turnos devolve o login ao último Claude que usaste, por isso não mudes para outro Claude a meio.", "To sign in to a new account: open the profile, click sign in and finish in the browser. Turnos hands the sign-in back to the Claude you used last, so do not switch to another Claude halfway."))
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 560)
        .onAppear(perform: atualizar)
        .onReceive(relogio) { _ in atualizar() }
    }

    func atualizar() { correr = Set(Claude.aCorrer().keys) }

    func criar() {
        let nome = novoNome.trimmingCharacters(in: .whitespaces)
        guard !nome.isEmpty else { return }
        _ = loja.novo(nome: nome, cor: novaCor)
        novoNome = ""
        novaCor = (novaCor + 1) % paleta.count
    }
}

// MARK: - Encaminhar links claude:// (regresso do início de sessão) para o perfil certo

/// O navegador devolve o início de sessão num link claude://. O macOS entrega-o sempre à primeira
/// instância do Claude (a principal). O Turnos fica dono do esquema claude:// e reenvia o link,
/// por Apple Event dirigido ao processo, para o Claude que estava ativo por último.
final class Encaminhador {
    static let shared = Encaminhador()
    private(set) var ultimo: pid_t?
    private let chave = "encaminharLinks"

    var ligado: Bool {
        get { UserDefaults.standard.object(forKey: chave) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: chave); aplicar() }
    }

    func iniciar() {
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.bundleIdentifier == claudeBundleID { self?.ultimo = app.processIdentifier }
        }
        if let f = NSWorkspace.shared.frontmostApplication, f.bundleIdentifier == claudeBundleID { ultimo = f.processIdentifier }
        aplicar()
        // O Claude volta a registar-se como dono de claude:// sempre que arranca (e às vezes depois).
        // Vigia: ao arrancar um Claude e a cada 2 s, se o esquema já não for do Turnos, reclama-o.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification,
                                                          object: nil, queue: .main) { [weak self] n in
            guard (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == claudeBundleID else { return }
            for t in [1.0, 3.0, 6.0, 12.0] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { self?.vigiar() } }
        }
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.vigiar() }
    }

    func vigiar() {
        guard ligado else { return }
        let dono = LSCopyDefaultHandlerForURLScheme("claude" as CFString)?.takeRetainedValue() as String?
        if dono?.lowercased() != Bundle.main.bundleIdentifier?.lowercased() {
            NSLog("Turnos: esquema claude:// estava com %@, reclamado", dono ?? "ninguém")
            aplicar()
        }
    }

    /// Faz do Turnos (ligado) ou do Claude (desligado) o dono do esquema claude://.
    func aplicar() {
        let dono = ligado ? (Bundle.main.bundleIdentifier ?? "io.github.alexandre2120.turnos") : claudeBundleID
        LSSetDefaultHandlerForURLScheme("claude" as CFString, dono as CFString)
    }

    func encaminhar(_ texto: String) {
        NSLog("Turnos: link claude recebido (último Claude ativo: %d)", ultimo ?? -1)
        let correr = NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == claudeBundleID && !$0.isTerminated }
        let alvo = correr.first { $0.processIdentifier == ultimo } ?? Claude.aCorrer()["principal"] ?? correr.first
        guard let alvo else {
            // Nenhum Claude aberto: abre o principal com o link
            if let app = Claude.app, let u = URL(string: texto) {
                NSWorkspace.shared.open([u], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            }
            return
        }
        let ev = NSAppleEventDescriptor(eventClass: AEEventClass(kInternetEventClass), eventID: AEEventID(kAEGetURL),
                                        targetDescriptor: NSAppleEventDescriptor(processIdentifier: alvo.processIdentifier),
                                        returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        ev.setParam(NSAppleEventDescriptor(string: texto), forKeyword: keyDirectObject)
        do {
            try ev.sendEvent(options: [.noReply], timeout: 10)
            NSLog("Turnos: link entregue ao Claude %d", alvo.processIdentifier)
            alvo.activate()
        } catch {
            NSLog("Turnos: falhou a entrega ao Claude %d: %@", alvo.processIdentifier, error.localizedDescription)
            alerta(L("Não consegui entregar o início de sessão ao Claude", "Could not hand the sign-in to Claude"),
                   L("Se o macOS pedir, deixa o Turnos controlar o Claude (Definições do Sistema > Privacidade e segurança > Automação) e volta a entrar.",
                     "If macOS asks, allow Turnos to control Claude (System Settings > Privacy & Security > Automation) and sign in again.") + " (\(error.localizedDescription))")
        }
    }
}

// MARK: - App

final class Controlador: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var item: NSStatusItem!
    private var janela: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let img = Bundle.main.image(forResource: "barra") {
            img.isTemplate = true; img.size = NSSize(width: 18, height: 18)
            item.button?.image = img
        } else {
            item.button?.image = NSImage(systemSymbolName: "person.2.circle", accessibilityDescription: "Turnos")
        }
        item.button?.toolTip = "Turnos"
        let menu = NSMenu(); menu.delegate = self; item.menu = menu
        _ = Loja.shared
        Encaminhador.shared.iniciar()
        Atalhos.shared.registar()
        NSAppleEventManager.shared().setEventHandler(self, andSelector: #selector(url(_:resposta:)),
                                                     forEventClass: AEEventClass(kInternetEventClass),
                                                     andEventID: AEEventID(kAEGetURL))
        if SMAppService.mainApp.status == .notRegistered { try? SMAppService.mainApp.register() }
        if ProcessInfo.processInfo.arguments.contains("--gestor") { mostrarGestor() }
    }

    @objc func url(_ evento: NSAppleEventDescriptor, resposta: NSAppleEventDescriptor) {
        guard let texto = evento.paramDescriptor(forKeyword: keyDirectObject)?.stringValue,
              let u = URL(string: texto) else { return }
        if u.scheme == "claude" { Encaminhador.shared.encaminhar(texto); return }
        guard u.scheme == "turnos" else { return }
        let id = u.lastPathComponent
        switch u.host {
        case "abrir": if let p = Loja.shared.perfis.first(where: { $0.id == id }) { Claude.abrir(p) }
        case "gestor": mostrarGestor()
        case "acessibilidade":
            _ = Arrumar.confiavel(pedir: true)
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
        case "atalho": if let p = Loja.shared.perfis.first(where: { $0.id == id }) { Dock.criarAtalho(p) }
        case "lado": Arrumar.lado(a: id == "grelha" ? .grelha : id == "dois-tercos" ? .principalDoisTercos : .colunas)
        default: break
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let correr = Claude.aCorrer()
        for (i, p) in Loja.shared.perfis.enumerated() {
            let mi = NSMenuItem(title: p.nome, action: #selector(abrir(_:)), keyEquivalent: i < 9 ? "\(i + 1)" : "")
            mi.keyEquivalentModifierMask = [.control, .command]
            mi.target = self; mi.representedObject = p.id
            mi.image = bola(corDe(p.cor))
            mi.state = correr[p.id] != nil ? .on : .off
            menu.addItem(mi)
        }
        menu.addItem(.separator())
        let lado = NSMenuItem(title: L("Lado a lado", "Side by side"), action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for (t, s) in [(L("Colunas", "Columns"), #selector(colunas)), (L("Grelha", "Grid"), #selector(grelha)), (L("Principal a 2/3", "First at 2/3"), #selector(doisTercos))] {
            let x = NSMenuItem(title: t, action: s, keyEquivalent: ""); x.target = self; sub.addItem(x)
        }
        lado.submenu = sub
        menu.addItem(lado)
        adicionar(menu, L("Gerir perfis…", "Manage profiles…"), #selector(mostrarGestor), ",")
        menu.addItem(.separator())
        let enc = NSMenuItem(title: L("Levar o login ao perfil ativo", "Send sign-in to the active profile"), action: #selector(alternarEncaminhar), keyEquivalent: "")
        enc.target = self; enc.state = Encaminhador.shared.ligado ? .on : .off
        enc.toolTip = L("Os links claude:// (regresso do login no navegador) vão para o último Claude que usaste, em vez de irem sempre para o principal.", "claude:// links (the browser sign-in callback) go to the Claude you used last, instead of always going to the first one.")
        menu.addItem(enc)
        let inicio = NSMenuItem(title: L("Abrir ao iniciar sessão", "Open at login"), action: #selector(alternarInicio), keyEquivalent: "")
        inicio.target = self; inicio.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(inicio)
        adicionar(menu, L("Sair do Turnos", "Quit Turnos"), #selector(sair), "q")
    }

    private func adicionar(_ m: NSMenu, _ t: String, _ s: Selector, _ k: String) {
        let x = NSMenuItem(title: t, action: s, keyEquivalent: k); x.target = self; m.addItem(x)
    }

    private func bola(_ cor: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 10, height: 10), flipped: false) { r in
            cor.setFill(); NSBezierPath(ovalIn: r).fill(); return true
        }
    }

    @objc func abrir(_ s: NSMenuItem) {
        if let id = s.representedObject as? String, let p = Loja.shared.perfis.first(where: { $0.id == id }) { Claude.abrir(p) }
    }
    @objc func colunas() { Arrumar.lado(a: .colunas) }
    @objc func grelha() { Arrumar.lado(a: .grelha) }
    @objc func doisTercos() { Arrumar.lado(a: .principalDoisTercos) }
    @objc func sair() { LSSetDefaultHandlerForURLScheme("claude" as CFString, claudeBundleID as CFString); NSApp.terminate(nil) }

    @objc func alternarEncaminhar() { Encaminhador.shared.ligado.toggle() }

    @objc func alternarInicio() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { alerta(L("Não consegui mudar o arranque", "Could not change the login item"), error.localizedDescription) }
    }

    @objc func mostrarGestor() {
        if janela == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: Gestor()))
            w.title = "Turnos"; w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false; w.center()
            janela = w
        }
        NSApp.activate()
        janela?.makeKeyAndOrderFront(nil)
    }
}

let app = NSApplication.shared
let controlador = Controlador()
app.delegate = controlador
app.setActivationPolicy(.accessory)
app.run()
