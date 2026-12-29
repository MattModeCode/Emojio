"""Regenerate Data/catalog.tsv with Python 3.9+ and curl. No runtime downloads."""

import argparse
import hashlib
from pathlib import Path
import re
import subprocess
import unicodedata
from xml.etree import ElementTree

DATA = Path(__file__).resolve().parents[1] / "Data"
UCD = "https://www.unicode.org/Public/18.0.0/"
CLDR = "https://raw.githubusercontent.com/unicode-org/cldr/release-49/common/"
SOURCES = {
    "DerivedName.txt": (UCD + "ucd/extracted/DerivedName.txt",
                        "ac6cf808ea4ee29323031d5ba9449de13da51398a3f5ce401546d8fceb976df7"),
    "categories.txt": (UCD + "ucd/extracted/DerivedGeneralCategory.txt",
                       "d6b151d2d40ee9b1876d26f417980f45ffae47b6055ccf7203cb31f07a030f94"),
    "emoji-test.txt": (UCD + "emoji/emoji-test.txt",
                       "8f3735cda1f92a779d78af67cf86066bb1f07143dc22f2ac29394d9bc57ab21a"),
    "en.xml": (CLDR + "annotations/en.xml",
               "14d0e9bb5003c085250df4ac7bd7ba1e26d92e74174d7a3a2f42dc16e07fb155"),
    "derived.xml": (CLDR + "annotationsDerived/en.xml",
                    "a4a6c1a4c341d94179cb116623c5f44c47400a5bc55da483423ef7430ecf622e"),
}

# First matching shortcut wins. Reserve familiar spellings before adding
# normalized Unicode names, then add only unambiguous CLDR keyword aliases.
SHORTCUTS = """
sob 😭 skull 💀 joy 😂 heart ❤️ fire 🔥 thumbsup 👍 smile 😄 eyes 👀
lambda λ pi π degrees ° infinity ∞ sqrt √ arrow_right → lamda λ
+1 👍 -1 👎 thumbsdown 👎 thumbs_up 👍 thumbs_down 👎 wave 👋 pray 🙏
rofl 🤣 laughing 😆 cry 😢 sweat_smile 😅 grin 😁 grinning 😀 smiley 😃
blush 😊 wink 😉 heart_eyes 😍 kissing_heart 😘 sunglasses 😎 thinking 🤔
flushed 😳 pleading_face 🥺 melting_face 🫠 upside_down 🙃 scream 😱
rage 😡 unamused 😒 weary 😩 tired_face 😫 pensive 😔 smirk 😏 yum 😋
stuck_out_tongue 😛 stuck_out_tongue_winking_eye 😜 neutral_face 😐
slight_smile 🙂 relaxed ☺️ innocent 😇 smiling_imp 😈 sleepy 😪 sleeping 😴 cold_sweat 😰
sweat 😓 confused 😕 disappointed 😞 broken_heart 💔 two_hearts 💕
red_heart ❤️ pink_heart 🩷 orange_heart 🧡 yellow_heart 💛 green_heart 💚
blue_heart 💙 purple_heart 💜 black_heart 🖤 white_heart 🤍 heartpulse 💗
sparkles ✨ star ⭐ tada 🎉 rocket 🚀 100 💯 ok_hand 👌 clap 👏
muscle 💪 raised_hands 🙌 handshake 🤝 crossed_fingers 🤞 v ✌️
point_right 👉 point_left 👈 point_up 👆 point_down 👇 writing_hand ✍️
shrug 🤷 facepalm 🤦 clown 🤡 ghost 👻 poop 💩 alien 👽 robot 🤖
dog 🐶 cat 🐱 coffee ☕ pizza 🍕 beer 🍺 cake 🍰 birthday 🎂
check ✅ white_check_mark ✅ heavy_check_mark ✔️ checkmark ✓ x ❌
warning ⚠️ question ❓ exclamation ❗ bulb 💡 zap ⚡ boom 💥
rainbow 🌈 sun ☀️ moon 🌙 earth 🌎 globe 🌐 rainbow_flag 🏳️‍🌈
degree ° deg ° celsius ℃ fahrenheit ℉ micro µ ohm Ω angstrom Å
times × multiply × divide ÷ plus_minus ± plusminus ± pm ± minus_plus ∓
neq ≠ ne ≠ not_equal ≠ approx ≈ approximately ≈ leq ≤ geq ≥ le ≤ ge ≥
lte ≤ gte ≥ equiv ≡ proportional ∝ inf ∞ integral ∫ int ∫ sum ∑ prod ∏
partial ∂ nabla ∇ del ∇ dot ⋅ cdot ⋅ cross × cbrt ∛ fourth_root ∜
forall ∀ exists ∃ in ∈ notin ∉ subset ⊂ subseteq ⊆ superset ⊃
union ∪ intersection ∩ emptyset ∅ therefore ∴ because ∵ angle ∠
perp ⊥ parallel ∥ and ∧ or ∨ not ¬ xor ⊕ real ℝ natural ℕ
integer ℤ complex ℂ rational ℚ hbar ℏ prime ′ double_prime ″
arrow_left ← arrow_up ↑ arrow_down ↓ arrow_left_right ↔ arrow_up_down ↕
right → left ← up ↑ down ↓ rightarrow → leftarrow ← leftrightarrow ↔
implies ⇒ iff ⇔ maps_to ↦ arrow_ne ↗ arrow_nw ↖ arrow_se ↘ arrow_sw ↙
command ⌘ cmd ⌘ option ⌥ alt ⌥ shift ⇧ control ⌃ ctrl ⌃ return ↩
escape ⎋ backspace ⌫ tab ⇥ space ␣ emdash — em_dash — endash – en_dash –
ellipsis … bullet • middot · section § paragraph ¶ dagger †
copyright © registered ® trademark ™ tm ™ euro € pound £ yen ¥ rupee ₹
bitcoin ₿ cent ¢ won ₩ half ½ quarter ¼ three_quarters ¾ third ⅓
squared ² cubed ³ sigma_final ς final_sigma ς varphi ϕ theta_symbol ϑ
"""


def sources(cache):
    for name, (url, expected) in SOURCES.items():
        raw = ((cache / name).read_bytes() if cache else
               subprocess.check_output(["curl", "-fsSL", "--retry", "3", url]))
        if hashlib.sha256(raw).hexdigest() != expected:
            raise ValueError(f"Source checksum mismatch for {name}")
        yield name, raw.decode("utf-8")


def properties(text):
    for row in text.splitlines():
        fields = row.partition("#")[0].strip()
        if fields:
            bounds, value = map(str.strip, fields.split(";"))
            start, end = bounds.split("..")[0], bounds.split("..")[-1]
            for cp in range(int(start, 16), int(end, 16) + 1):
                yield chr(cp), value.replace("*", f"{cp:04X}")


def slug(name):
    ascii_name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    return re.sub("[^a-z0-9]+", "_", ascii_name.lower()).strip("_")


def catalogue(files):
    words = SHORTCUTS.split()
    aliases = dict(zip(words[::2], words[1::2]))
    if 2 * len(aliases) != len(words):
        raise ValueError("Duplicate or unpaired shortcut")
    greek = "alpha beta gamma delta epsilon zeta eta theta iota kappa".split()
    greek += "lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega".split()
    for name, char in zip(greek, "αβγδεζηθικλμνξοπρστυφχψω"):
        aliases[name] = char
        aliases["capital_" + name] = char.upper()
        aliases[name + "_upper"] = char.upper()
    for i, (sup, sub) in enumerate(zip("⁰¹²³⁴⁵⁶⁷⁸⁹", "₀₁₂₃₄₅₆₇₈₉")):
        aliases["sup" + str(i)] = sup
        aliases["sub" + str(i)] = sub

    def add_name(name, glyph):
        key = slug(name)
        if not key or len(key) > 128 or aliases.get(key, glyph) != glyph:
            suffix = "_".join(f"{ord(c):04x}" for c in glyph)
            key = key[:127 - len(suffix)].rstrip("_") + "_" + suffix
        if aliases.setdefault(key, glyph) != glyph:
            raise ValueError(f"Name collision on {key}")

    emoji = {}
    for row in files["emoji-test.txt"].splitlines():
        if not row or row.startswith("#"):
            continue
        codes, info = row.split(";", 1)
        status, _, label = info.partition("#")
        if status.strip() not in ("fully-qualified", "component"):
            continue
        glyph = "".join(chr(int(code, 16)) for code in codes.split())
        rendered, version, name = label.split(maxsplit=2)
        if rendered != glyph or not version.startswith("E"):
            raise ValueError(f"Malformed emoji row {row}")
        emoji[glyph.replace("\ufe0f", "")] = glyph
        add_name(name, glyph)
        if len(glyph) == 2 and all(0x1f1e6 <= ord(c) <= 0x1f1ff for c in glyph):
            aliases["flag_" + "".join(chr(ord(c) - 0x1f1e6 + 97) for c in glyph)] = glyph
    if len(emoji) != 3963 + 9:
        raise ValueError("Incomplete Emoji 18.0 set")
    for key, glyph in list(aliases.items()):
        for tone in range(1, 6):
            toned = glyph.replace("\ufe0f", "") + chr(0x1f3fa + tone)
            if toned in emoji:
                aliases[key + "_tone" + str(tone)] = emoji[toned]

    printable = {char for char, category in properties(files["categories.txt"])
                 if category[0] in "LMNPS" or category == "Zs"}
    for glyph, name in properties(files["DerivedName.txt"]):
        if glyph in printable:
            add_name(name, glyph)

    keywords = {}
    for path in ("en.xml", "derived.xml"):
        for item in ElementTree.fromstring(files[path]).iter("annotation"):
            glyph = emoji.get(item.attrib["cp"])
            if not glyph or not item.text:
                continue
            if item.get("type") == "tts":
                add_name(item.text, glyph)
            elif not any(0x1f3fb <= ord(c) <= 0x1f3ff for c in glyph):
                for word in item.text.split("|"):
                    key = slug(word)
                    if len(key) >= 2:
                        keywords.setdefault(key, set()).add(glyph)
    for key, candidates in keywords.items():
        if len(candidates) == 1:
            aliases.setdefault(key, next(iter(candidates)))

    required = printable.union(emoji.values())
    actual = set(aliases.values())
    if required != actual:
        raise ValueError(f"Missing {required - actual!r}, unexpected {actual - required!r}")
    for key in aliases:
        if not re.fullmatch("[a-z0-9_+-]{1,128}", key):
            raise ValueError(f"Invalid shortcode {key!r}")
    print(f"{len(printable):,} printable characters, {len(emoji):,} emoji including components, "
          f"{len(actual):,} unique outputs, {len(aliases):,} aliases")
    return "".join(f"{key}\t{value}\n" for key, value in aliases.items()).encode("utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", type=Path, help="Read predownloaded source files instead")
    parser.add_argument("--check", action="store_true", help="Compare with the bundled catalogue")
    args = parser.parse_args()
    generated = catalogue(dict(sources(args.cache)))
    output = DATA / "catalog.tsv"
    if args.check:
        if output.read_bytes() != generated:
            raise SystemExit("Bundled catalogue differs from the pinned Unicode sources")
    else:
        output.write_bytes(generated)
