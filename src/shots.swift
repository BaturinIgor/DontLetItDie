import AppKit
// Builds the nine App Store pictures (1320 x 2868) from posters/ and screens/.
// Run on a Mac, from src/:  mkdir -p out && swiftc shots.swift -o /tmp/shots && /tmp/shots screens posters out
// Font: the system one, SF Pro Rounded Black (NSFont.systemFont weight .black, design .rounded), line height 0.92.
// Titles start at 176 pt on posters and 150 pt on screens and shrink by 4 pt until they fit their box (top-left coordinates).
let S = CommandLine.arguments[1], U = CommandLine.arguments[2], O = CommandLine.arguments[3]
let W: CGFloat = 1320, H: CGFloat = 2868
func hex(_ v: Int) -> NSColor { NSColor(srgbRed: CGFloat(v >> 16 & 255)/255, green: CGFloat(v >> 8 & 255)/255, blue: CGFloat(v & 255)/255, alpha: 1) }
func load(_ p: String) -> CGImage { NSBitmapImageRep(data: try! Data(contentsOf: URL(fileURLWithPath: p)))!.cgImage! }
let ink = hex(0x2A1408), pale = hex(0xFFF6D6)
func text(_ s: String, size: CGFloat, color: NSColor, box: CGRect) { // box in top-left coordinates
    var z = size
    while true {
        let base = NSFont.systemFont(ofSize: z, weight: .black)
        let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: z)!
        let st = NSMutableParagraphStyle(); st.alignment = .center; st.lineHeightMultiple = 0.92
        let a = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: st])
        let r = a.boundingRect(with: CGSize(width: box.width, height: 9999), options: [.usesLineFragmentOrigin])
        if r.height > box.height || r.width > box.width { z -= 4; continue }
        let y = H - box.minY - (box.height + r.height)/2
        a.draw(with: CGRect(x: box.minX, y: y, width: box.width, height: r.height), options: [.usesLineFragmentOrigin]); return
    }
}
func make(_ name: String, _ body: (CGContext) -> Void) {
    let c = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.interpolationQuality = .high
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    body(c)
    try! NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(O)/0\(name).png"))
}
func art(_ name: String, _ file: String, _ title: String, _ color: NSColor, box: CGRect, fix: ((CGContext) -> Void)? = nil) {
    make(name) { c in
        let i = load("\(U)/\(file).png"), h = W * CGFloat(i.height)/CGFloat(i.width)
        // the sky or the flat colour goes on above the drawing: its top row, stretched
        let row = i.cropping(to: CGRect(x: 0, y: 0, width: i.width, height: 1))!
        c.draw(row, in: CGRect(x: 0, y: h - 2, width: W, height: H - h + 2))
        c.draw(i, in: CGRect(x: 0, y: 0, width: W, height: h))
        fix?(c)
        text(title, size: 176, color: color, box: box)
    }
}
func app(_ name: String, _ file: String, _ title: String, _ bg: Int, _ color: NSColor) {
    make(name) { c in
        c.setFillColor(hex(bg).cgColor); c.fill(CGRect(x: 0, y: 0, width: W, height: H))
        let i = load("\(S)/\(file).png"), w: CGFloat = 1000, h = w * CGFloat(i.height)/CGFloat(i.width), x = (W - w)/2, y: CGFloat = 72
        let r = CGRect(x: x, y: y, width: w, height: h)
        c.setFillColor(hex(0x141412).cgColor); c.addPath(CGPath(roundedRect: r.insetBy(dx: -24, dy: -24), cornerWidth: 144, cornerHeight: 144, transform: nil)); c.fillPath()
        c.saveGState(); c.addPath(CGPath(roundedRect: r, cornerWidth: 122, cornerHeight: 122, transform: nil)); c.clip(); c.draw(i, in: r); c.restoreGState()
        text(title, size: 150, color: color, box: CGRect(x: 70, y: 90, width: W - 140, height: 420))
    }
}
let k = W/756 // art pixels to canvas
art("1", "01", "Somebody\nshould\nsave him.", ink, box: CGRect(x: 80, y: 180, width: W - 160, height: 900))
app("2", "main", "One press a day\nkeeps Kevin alive", 0xFF9A56, ink)
art("3", "03", "One Kevin.\nThe whole\nplanet.", pale, box: CGRect(x: 80, y: 150, width: W - 160, height: 860))
app("4", "worried", "Seconds left.\nYour move.", 0xE0283C, pale)
art("5", "05", "Everyone\nthought someone\nelse would.", pale, box: CGRect(x: 80, y: 180, width: W - 160, height: 900))
art("6", "06", "Be the one\nwho did.", ink, box: CGRect(x: 80, y: 200, width: W - 160, height: 900))
app("7", "yard", "We remember\nthe ones we lost", 0x4A4051, pale)
app("8", "cards", "Save him,\nkeep the card", 0xFFD02E, ink)
art("9", "09", "He knows\nhow this\nends.", pale, box: CGRect(x: 80, y: 180, width: W - 160, height: 860))
