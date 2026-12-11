// Gera o ícone 1024×1024 do app: uso `swift make_icon.swift saida.png`
import Cocoa

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// fundo arredondado com gradiente (padrão de ícones macOS: margem de ~100px)
let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
let bg = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)
NSGradient(starting: NSColor(calibratedRed: 0.36, green: 0.42, blue: 0.95, alpha: 1),
           ending: NSColor(calibratedRed: 0.20, green: 0.22, blue: 0.62, alpha: 1))!.draw(in: bg, angle: -90)

// "folha" de calendário
let page = NSRect(x: 232, y: 210, width: 560, height: 540)
NSColor.white.setFill()
NSBezierPath(roundedRect: page, xRadius: 60, yRadius: 60).fill()
let top = NSBezierPath(roundedRect: NSRect(x: 232, y: 610, width: 560, height: 140), xRadius: 60, yRadius: 60)
top.append(NSBezierPath(rect: NSRect(x: 232, y: 610, width: 560, height: 70)))
NSColor(calibratedRed: 0.93, green: 0.33, blue: 0.45, alpha: 1).setFill()
top.fill()
// argolas
NSColor(calibratedWhite: 0.95, alpha: 1).setFill()
for x in [352.0, 640.0] { NSBezierPath(roundedRect: NSRect(x: x, y: 700, width: 34, height: 90), xRadius: 17, yRadius: 17).fill() }

// símbolo ψ
let style = NSMutableParagraphStyle(); style.alignment = .center
let font = NSFont(name: "Georgia-Italic", size: 360) ?? NSFont.systemFont(ofSize: 360, weight: .semibold)
let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(calibratedRed: 0.22, green: 0.25, blue: 0.68, alpha: 1),
                                            .paragraphStyle: style]
NSAttributedString(string: "ψ", attributes: attrs).draw(in: NSRect(x: 232, y: 170, width: 560, height: 440))

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
