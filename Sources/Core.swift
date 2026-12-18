import Foundation

struct Composer {
    private(set) var query: String?
    mutating func cancel() { query = nil }
    mutating func backspace() {
        if query?.isEmpty == true { cancel() } else { query?.removeLast() }
    }
    static func valid(_ c: Character) -> Bool {
        c.isASCII && (c.isLetter || c.isNumber || "_+-".contains(c))
    }
    mutating func type(_ c: Character, boundary: Bool) -> String? {
        if c == ":" {
            if let value = query {
                cancel()
                return value.isEmpty ? nil : value
            }
            if boundary { query = "" }
        } else if Self.valid(c), let value = query, value.utf8.count < 128 {
            query = value + c.lowercased()
        } else { cancel() }
        return nil
    }
}

struct Hit {
    let name: String
    let glyph: String
}

// Keep one UTF-8 buffer. Offsets also encode the source's popularity ordering.
final class Catalog {
    private let bytes: [UInt8]
    private let offsets: [Int]
    private let custom: [String:String]
    private var recent: [String]
    private let defaults: UserDefaults?
    init(path: String, custom: [String:String] = [:], defaults: UserDefaults? = nil) {
        self.custom = custom
        self.defaults = defaults
        recent = Array((defaults?.stringArray(forKey: "recent") ?? []).prefix(32))
        let data = [UInt8](try! Data(contentsOf: URL(fileURLWithPath: path)))
        bytes = data
        var rows = [Int]()
        for i in data.indices where i == 0 || data[i-1] == 10 { rows.append(i) }
        rows.sort { a,b in
            var i = a, j = b
            while data[i] == data[j] && data[i] != 9 { i += 1; j += 1 }
            return data[i] < data[j]
        }
        offsets = rows
    }
    func learn(_ name: String) {
        // Repeated choices count until they age out of the same local history.
        recent = [name] + recent.prefix(31)
        defaults?.set(recent, forKey: "recent")
    }
    private func start(_ key: [UInt8]) -> Int {
        var lo = 0, hi = offsets.count
        while lo < hi {
            let mid = (lo + hi)/2, pos = offsets[mid]
            var i = 0
            while i < key.count && bytes[pos+i] == key[i] { i += 1 }
            if i < key.count && bytes[pos+i] < key[i] { lo = mid+1 }
            else { hi = mid }
        }
        return lo
    }
    private func hit(_ pos: Int) -> Hit {
        var tab = pos
        while bytes[tab] != 9 { tab += 1 }
        var end = tab+1
        while end < bytes.count && bytes[end] != 10 { end += 1 }
        return Hit(name: String(decoding: bytes[pos..<tab], as: UTF8.self),
                   glyph: String(decoding: bytes[(tab+1)..<end], as: UTF8.self))
    }
    func exact(_ name: String) -> String? {
        if let value = custom[name] { return value }
        let i = start(Array(name.utf8))
        guard i < offsets.count else { return nil }
        let row = hit(offsets[i])
        return row.name == name ? row.glyph : nil
    }
    func search(_ prefix: String) -> [Hit] {
        let key = Array(prefix.utf8)
        var found = [Hit]()
        func add(_ name: String) {
            guard found.count < 5, let value = exact(name),
                  !found.contains(where: { $0.glyph == value }) else { return }
            found.append(Hit(name: name, glyph: value))
        }
        add(prefix)
        if prefix.isEmpty {
            for name in recent where found.count < 5 { add(name) }
        } else {
            let exactGlyph = found.first?.glyph
            var counts = [String:Int]()
            var choices = [Hit]()
            for name in recent where name.hasPrefix(prefix) {
                guard let glyph = exact(name) else { continue }
                counts[glyph, default: 0] += 1
                if counts[glyph] == 1 && glyph != exactGlyph {
                    choices.append(Hit(name: name, glyph: glyph))
                }
            }
            // Stable sorting breaks frequency ties by most recent selection.
            choices.sort { counts[$0.glyph, default: 0] > counts[$1.glyph, default: 0] }
            found.append(contentsOf: choices.prefix(5 - found.count))
            // Promote only a repeated favourite. Keep the literal match one arrow away.
            if let exactGlyph, custom[prefix] == nil, let favourite = choices.first,
               counts[favourite.glyph, default: 0] > max(1, counts[exactGlyph, default: 0]) {
                found.swapAt(0, 1)
            }
        }
        if found.count == 5 { return found }
        for name in custom.keys.sorted() where name.hasPrefix(prefix) { add(name) }
        let lo = start(key), hi = start(key + [127])
        // Select the earliest source rows without sorting broad ranges like "c".
        var best = [Int]()
        for pos in offsets[lo..<hi] {
            if best.count == 24 && pos >= best[23] { continue }
            best.insert(pos, at: best.firstIndex(where: { $0 > pos }) ?? best.count)
            if best.count > 24 { best.removeLast() }
        }
        for pos in best where found.count < 5 { add(hit(pos).name) }
        if found.isEmpty && (3...32).contains(key.count) {
            // Recover a transposition, extra letter, substitution or missing letter.
            for i in key.indices where found.count < 5 {
                var k = key
                if i > 0 {
                    k.swapAt(i-1,i)
                    add(String(decoding: k, as: UTF8.self))
                }
                k = key
                k.remove(at:i)
                add(String(decoding:k, as: UTF8.self))
            }
            for i in 0...key.count where found.count < 5 {
                for c in UInt8(97)...122 where found.count < 5 {
                    var k = key
                    k.insert(c, at:i)
                    add(String(decoding:k, as: UTF8.self))
                    if i < key.count {
                        k.remove(at:i+1)
                        add(String(decoding:k, as: UTF8.self))
                    }
                }
            }
        }
        return found
    }
}

enum Replacement { case untouched, committed, uncertain }
