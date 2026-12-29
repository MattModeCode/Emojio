import Foundation

// Keep assertions active in the optimized build used for timing.
func check(_ passed: Bool, _ detail: @autoclosure () -> String,
           line: UInt = #line) {
    if !passed { fatalError("Tests/main.swift:\(line) \(detail())") }
}

func compose(_ input: String, boundary: Bool = true) -> String? {
    var composer = Composer()
    var result: String?
    for c in input {
        if let name = composer.type(c, boundary: boundary) {
            check(result == nil, "unexpected second completion in \(input)")
            result = name
        }
    }
    return result
}

check(compose(":SoB:") == "sob", "case folding")
check(compose(":+1:") == "+1", "plus alias")
check(compose(":x-y_z:") == "x-y_z", "hyphen and underscore")
check(compose("::") == nil, "empty alias")
check(compose(":pi:", boundary: false) == nil, "mid-word trigger")
for text in ["https://host:443", "11:20:30", "name:sob:", "x::pi:"] {
    check(compose(text, boundary: false) == nil, "unexpected expansion in \(text)")
}
for c in [" ", "/", ".", "\n", "\t", "é", "π", "👩🏾‍💻"] {
    check(compose(":so\(c)b:") == nil, "invalid input \(c.debugDescription)")
}
let limit = String(repeating: "a", count: 128)
check(compose(":\(limit):") == limit, "maximum alias")
check(compose(":\(limit)b:") == nil, "overflow")

// Reproducible traces. Compare each transition with an editable ASCII buffer.
var seed: UInt64 = 0x454D4F4A494F
func draw(_ count: Int) -> Int {
    seed = seed &* 6364136223846793005 &+ 1442695040888963407
    return Int(seed >> 32) % count
}
let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_+-0123456789")
for trace in 0..<100_000 {
    var composer = Composer()
    var active = false
    var buffer = ""
    for step in 0..<(8 + draw(33)) {
        var expected: String?
        var actual: String?
        switch draw(20) {
        case 0:
            composer.cancel()
            active = false
        case 1, 2, 3:
            composer.backspace()
            if active && !buffer.isEmpty { buffer.removeLast() } else { active = false }
        case 4:
            actual = composer.type(" ", boundary: true)
            active = false
        default:
            let boundary = draw(4) != 0
            let key: Character = !active || draw(6) == 0 ? ":" : alphabet[draw(alphabet.count)]
            actual = composer.type(key, boundary: boundary)
            if !active {
                active = boundary
                buffer = ""
            } else if key == ":" {
                if !buffer.isEmpty { expected = buffer.lowercased() }
                active = false
            } else {
                buffer.append(key)
            }
        }
        check(actual == expected && composer.query == (active ? buffer.lowercased() : nil),
              "trace \(trace), step \(step), expected \(String(describing: expected)), got \(String(describing: actual)), buffer \(buffer)")
    }
}
print("Passed 100,000 randomized editing sequences")

let path = "Data/catalog.tsv"
let custom = "👩🏾‍💻"
let catalog = Catalog(path: path, custom: ["my_dev": custom])
for (name, glyph) in ["sob":"😭", "skull":"💀", "lambda":"λ", "pi":"π", "degrees":"°",
                      "smiling_imp":"😈", "imp":"👿",
                      "sqrt":"√", "infinity":"∞", "arrow_right":"→", "heart":"❤️", "my_dev":custom] {
    check(catalog.exact(name) == glyph, "incorrect :\(name):")
    check(catalog.search(name).first?.glyph == glyph, "exact match should lead for :\(name):")
}
check(catalog.search("sku").contains { $0.glyph == "💀" }, "skull prediction")
check(catalog.search("skulll").contains { $0.glyph == "💀" }, "extra letter")
check(catalog.search("sklul").contains { $0.glyph == "💀" }, "transposed letters")
check(catalog.exact("not_a_real_shortcode_928462") == nil, "unknown alias")
catalog.learn("skull")
check(catalog.search("").first?.name == "skull", "prediction after learning")

func testPredictions() {
    let suite = "EmojioTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(["penguin", "skull"], forKey: "recent")
    let picker = Catalog(path: path, defaults: defaults)
    check(picker.search("").first?.name == "penguin", "preserve existing recents")
    check(picker.search("pen").first?.name == "pen", "exact match by default")
    picker.learn("pensive")
    check(picker.search("pen").first?.name == "pen", "one choice should not override an exact match")
    picker.learn("pensive")
    let hits = picker.search("pen")
    check(hits.first?.name == "pensive", "repeated choice should lead")
    check(hits.dropFirst().first?.name == "pen" && picker.exact("pen") == "🖊️", "retain exact pen in second place")
    check(hits.count <= 5 && Set(hits.map(\.glyph)).count == hits.count, "distinct predictions")
    check(picker.search("penc").first?.name == "pencil", "respect narrowing prefixes")
    picker.learn("pencil")
    check(picker.search("").first?.name == "pencil", "bare colon uses recency")
    let restored = Catalog(path: path, defaults: defaults)
    check(restored.search("pen").first?.name == "pensive", "frequency survives reload and a newer choice")
    let overridden = Catalog(path: path, custom: ["pen": "π"], defaults: defaults)
    check(overridden.search("pen").first?.glyph == "π", "respect exact custom shortcuts")
    restored.learn("pen")
    restored.learn("pen")
    check(restored.search("pen").first?.name == "pen", "exact match wins a frequency tie")
    restored.learn("pensive_face")
    check(restored.search("pen").first?.glyph == "😔", "matching aliases count towards the same emoji")
    for _ in 0..<4 { restored.learn("penguin") }
    check(restored.search("pen").first?.name == "penguin", "adapt to a new favourite")
    for _ in 0..<32 { restored.learn("sob") }
    check(restored.search("pen").first?.name == "pen", "expire choices outside the last 32")
    check(defaults.stringArray(forKey: "recent")?.count == 32, "bound persisted history")
}
testPredictions()

func validateCatalogue() throws -> [String] {
    // Split bytes so combining marks cannot merge with a delimiter.
    let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
    var seen = Set<String>()
    var queries = [String]()
    for row in bytes.split(separator: 10) {
        let fields = row.split(separator: 9)
        check(fields.count == 2, "invalid row \(seen.count + 1)")
        let name = String(decoding: fields[0], as: UTF8.self)
        check(seen.insert(name).inserted, "duplicate :\(name):")
        check(compose(":\(name):") == name, "untypable :\(name):")
        check(catalog.exact(name)?.utf8.elementsEqual(fields[1]) == true, "wrong bytes for :\(name):")
        if seen.count.isMultiple(of: 200) {
            queries.append(String(name.prefix(1 + draw(name.count))))
        }
    }
    check(seen.count > 100_000, "incomplete catalogue")
    print("Verified \(seen.count) aliases")
    return queries
}

let prefixes = try validateCatalogue()
let common = ["", "s", "so", "sob", "sk", "sku", "skull", "pi", "lamb", "lamda", "skulll", "xyzzy"]
let clock = ContinuousClock()
var samples = [Duration]()
var hits = 0
for i in 0..<2_000 {
    let query = i.isMultiple(of: 2) ? prefixes[draw(prefixes.count)] : common[draw(common.count)]
    let start = clock.now
    let results = catalog.search(query)
    samples.append(start.duration(to: clock.now))
    hits += results.count
}
samples.sort()
print("Search p95 over \(samples.count) queries (\(hits) hits): \(samples[samples.count * 95 / 100 - 1])")
