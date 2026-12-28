"""Generate typed Kotlin / Compose design tokens from W3C DTCG token files (Format Module 2025.10).

Called by tokens-compose.sh; see that file for usage. Standard library only, deterministic: the
same input always gives byte-identical output, so CI can fail on drift with --check.

Model
- Base files are merged in order (later wins); each mode file is merged over the merged base to
  give one token tree per mode. Aliases ("{group.token}") are resolved per mode.
- Within each top-level group, a token whose resolved value differs between modes is *themed*: it
  becomes a property of an @Immutable data class (`<Prefix><Group>Theme`) with one instance per
  mode in its companion, provided through a staticCompositionLocalOf by `<Prefix>TokenTheme(mode)`
  and read through `<Prefix>Tokens.<group>Theme`. Every other token is a property of
  `object <Prefix><Group>Tokens`.
- Unsupported types or values are reported and skipped, never guessed. Any error exits 1 and
  writes nothing.
"""
import hashlib
import json
import math
import re
import sys

GENERATOR = "gr-kmp tokens-compose 1.0.0"

KOTLIN_RESERVED = {
    "as", "break", "class", "continue", "do", "else", "false", "for", "fun", "if", "in",
    "interface", "is", "null", "object", "package", "return", "super", "this", "throw", "true",
    "try", "typealias", "typeof", "val", "var", "when", "while",
    # members every generated data class already has
    "copy", "equals", "hashCode", "toString",
}

FONT_WEIGHT_NAMES = {
    "thin": 100, "hairline": 100,
    "extra-light": 200, "ultra-light": 200,
    "light": 300,
    "normal": 400, "regular": 400, "book": 400,
    "medium": 500,
    "semi-bold": 600, "demi-bold": 600,
    "bold": 700,
    "extra-bold": 800, "ultra-bold": 800,
    "black": 900, "heavy": 900,
    "extra-black": 950, "ultra-black": 950,
}

BODY_MARKER = "// BEGIN TOKENS"

ALIAS = re.compile(r"^\{([^{}]+)\}$")


class TokenError(Exception):
    pass


# ---------------------------------------------------------------- loading and merging

def load(path):
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
    except OSError as e:
        raise TokenError("cannot read %s: %s" % (path, e.strerror))
    except ValueError as e:
        raise TokenError("%s is not valid JSON: %s" % (path, e))
    if not isinstance(data, dict):
        raise TokenError("%s: the top level must be a JSON object" % path)
    return data


def merge(into, other):
    """Deep-merge group objects; a token (an object with $value) replaces whole."""
    for key, val in other.items():
        if (isinstance(val, dict) and "$value" not in val and isinstance(into.get(key), dict)
                and "$value" not in into[key]):
            merge(into[key], val)
        else:
            into[key] = json.loads(json.dumps(val))
    return into


def flatten(tree, source):
    """Return {path: token} with inherited $type, in document order."""
    out = {}

    def walk(node, path, inherited):
        group_type = node.get("$type", inherited) if isinstance(node, dict) else inherited
        for key, val in node.items():
            if key.startswith("$"):
                continue
            if any(c in key for c in "{}."):
                raise TokenError("%s: name %r contains '{', '}' or '.'" % (source, key))
            if not isinstance(val, dict):
                raise TokenError("%s: %s is neither a token nor a group" % (source, ".".join(path + [key])))
            if "$value" in val:
                tok = dict(val)
                tok.setdefault("$type", group_type)
                out[".".join(path + [key])] = tok
            else:
                walk(val, path + [key], group_type)

    walk(tree, [], None)
    return out


# ---------------------------------------------------------------- alias resolution

def resolve_all(tokens, mode):
    resolved = {}

    def resolve_value(value, stack):
        if isinstance(value, str):
            m = ALIAS.match(value.strip())
            if m:
                return resolve_token(m.group(1), stack)[1]
            return value
        if isinstance(value, list):
            return [resolve_value(v, stack) for v in value]
        if isinstance(value, dict):
            return {k: resolve_value(v, stack) for k, v in value.items()}
        return value

    def resolve_token(path, stack):
        if path in resolved:
            return resolved[path]
        if path in stack:
            raise TokenError("mode %s: alias cycle %s" % (mode, " -> ".join(stack + [path])))
        if path not in tokens:
            via = (" (referenced from %s)" % stack[-1]) if stack else ""
            raise TokenError("mode %s: unknown token {%s}%s" % (mode, path, via))
        tok = tokens[path]
        raw = tok["$value"]
        ttype = tok.get("$type")
        m = ALIAS.match(raw.strip()) if isinstance(raw, str) else None
        if m and ttype is None:
            ttype = resolve_token(m.group(1), stack + [path])[0]
        value = resolve_value(raw, stack + [path])
        resolved[path] = (ttype, value)
        return resolved[path]

    for p in tokens:
        resolve_token(p, [])
    return resolved


# ---------------------------------------------------------------- value conversion (Kotlin / Compose)

def num(x):
    x = float(x)
    if not math.isfinite(x):
        raise TokenError("non-finite number")
    s = repr(round(x, 6))
    if "e" in s or "E" in s:
        s = "%.6f" % x
    return s if "." in s else s + ".0"


def flt(x):
    return num(x) + "f"


def unit_lit(x, suffix):
    v = num(x)
    return ("(%s).%s" % (v, suffix)) if v.startswith("-") else "%s.%s" % (v, suffix)


def channel(x):
    """0..1 to 0..255, rounding half up (Python's round() rounds half to even)."""
    return max(0, min(255, int(math.floor(float(x) * 255 + 0.5))))


def hex_argb(s, where):
    h = s.strip().lstrip("#")
    if not re.fullmatch(r"[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8}", h):
        raise TokenError("%s: %r is not a hex colour" % (where, s))
    if len(h) in (3, 4):
        h = "".join(c * 2 for c in h)
    rgb, a = h[:6], (h[6:] if len(h) == 8 else "ff")
    return (a + rgb).upper()


def color(v, where):
    USE.add("Color")
    if isinstance(v, str):
        return "Color(0x%s)" % hex_argb(v, where)
    if isinstance(v, dict):
        space = v.get("colorSpace")
        comps = v.get("components")
        alpha = v.get("alpha", 1)
        ok = isinstance(comps, list) and len(comps) == 3 and all(isinstance(c, (int, float)) for c in comps)
        if space == "srgb" and ok:
            return "Color(0x%02X%02X%02X%02X)" % (channel(alpha), channel(comps[0]), channel(comps[1]), channel(comps[2]))
        if space == "display-p3" and ok:
            USE.add("ColorSpaces")
            return ("Color(red = %s, green = %s, blue = %s, alpha = %s, colorSpace = ColorSpaces.DisplayP3)"
                    % (flt(comps[0]), flt(comps[1]), flt(comps[2]), flt(alpha)))
        if isinstance(v.get("hex"), str):
            warn("%s: colour space %r is not generated exactly; using its hex fallback" % (where, space))
            argb = hex_argb(v["hex"], where)
            if alpha != 1:
                argb = "%02X%s" % (channel(alpha), argb[2:])
            return "Color(0x%s)" % argb
        raise TokenError("%s: colour space %r without a hex fallback is not supported" % (where, space))
    raise TokenError("%s: unsupported colour value %r" % (where, v))


def dim_value(v, where, rem):
    if isinstance(v, dict) and "value" in v:
        val, unit = v["value"], v.get("unit", "px")
    elif isinstance(v, str):
        m = re.fullmatch(r"\s*(-?[0-9]*\.?[0-9]+)\s*(px|rem|dp)?\s*", v)
        if not m:
            raise TokenError("%s: %r is not a dimension" % (where, v))
        val, unit = float(m.group(1)), m.group(2) or "px"
    elif isinstance(v, (int, float)) and not isinstance(v, bool):
        val, unit = v, "px"
    else:
        raise TokenError("%s: unsupported dimension %r" % (where, v))
    if unit in ("px", "dp"):
        return float(val)
    if unit == "rem":
        return float(val) * rem
    raise TokenError("%s: unit %r is not supported (px or rem)" % (where, unit))


def dp(v, where, rem):
    USE.add("dp")
    return unit_lit(dim_value(v, where, rem), "dp")


def sp(v, where, rem):
    USE.add("sp")
    return unit_lit(dim_value(v, where, rem), "sp")


def duration(v, where):
    if isinstance(v, dict) and "value" in v:
        val, unit = float(v["value"]), v.get("unit", "ms")
    elif isinstance(v, str):
        m = re.fullmatch(r"\s*([0-9]*\.?[0-9]+)\s*(ms|s)\s*", v)
        if not m:
            raise TokenError("%s: %r is not a duration" % (where, v))
        val, unit = float(m.group(1)), m.group(2)
    else:
        raise TokenError("%s: unsupported duration %r" % (where, v))
    if unit not in ("ms", "s"):
        raise TokenError("%s: unit %r is not supported (ms or s)" % (where, unit))
    us = round(val * (1_000_000 if unit == "s" else 1000))
    if us % 1000 == 0:
        USE.add("milliseconds")
        return "%d.milliseconds" % (us // 1000)
    USE.add("microseconds")
    return "%d.microseconds" % us


def font_weight(v, where):
    USE.add("FontWeight")
    if isinstance(v, str):
        key = v.strip().lower().replace(" ", "-").replace("_", "-")
        if key not in FONT_WEIGHT_NAMES:
            raise TokenError("%s: unknown font weight %r" % (where, v))
        n = FONT_WEIGHT_NAMES[key]
    elif isinstance(v, (int, float)) and not isinstance(v, bool) and 1 <= v <= 1000:
        n = int(round(v))
    else:
        raise TokenError("%s: unsupported font weight %r" % (where, v))
    return "FontWeight.W%d" % n if n % 100 == 0 and 100 <= n <= 900 else "FontWeight(%d)" % n


def font_family(v, where):
    if isinstance(v, list) and v and all(isinstance(x, str) for x in v):
        return json.dumps(v[0])
    if isinstance(v, str):
        return json.dumps(v)
    raise TokenError("%s: unsupported font family %r" % (where, v))


def cubic(v, where):
    if isinstance(v, list) and len(v) == 4 and all(isinstance(x, (int, float)) for x in v):
        if not (0 <= v[0] <= 1 and 0 <= v[2] <= 1):
            raise TokenError("%s: cubicBezier x values must be within [0, 1]" % where)
        USE.add("CubicBezierEasing")
        return "CubicBezierEasing(%s)" % ", ".join(flt(x) for x in v)
    raise TokenError("%s: unsupported cubicBezier %r" % (where, v))


def number(v, where):
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        return flt(v)
    raise TokenError("%s: unsupported number %r" % (where, v))


def typography(v, where, rem):
    """A TextStyle without fontFamily: Compose families are resources, so the family name is
    emitted beside it (<member>FontFamily) for the design system to resolve."""
    if not isinstance(v, dict):
        raise TokenError("%s: typography must be an object" % where)
    USE.add("TextStyle")
    args = []
    size = None
    if "fontSize" in v:
        size = dim_value(v["fontSize"], where + ".fontSize", rem)
        USE.add("sp")
        args.append("fontSize = %s" % unit_lit(size, "sp"))
    if "fontWeight" in v:
        args.append("fontWeight = %s" % font_weight(v["fontWeight"], where + ".fontWeight"))
    if "letterSpacing" in v:
        args.append("letterSpacing = %s" % sp(v["letterSpacing"], where + ".letterSpacing", rem))
    if "lineHeight" in v:
        lh = v["lineHeight"]
        if isinstance(lh, (int, float)) and not isinstance(lh, bool):
            USE.add("em")
            args.append("lineHeight = %s" % unit_lit(lh, "em"))
        else:
            args.append("lineHeight = %s" % sp(lh, where + ".lineHeight", rem))
    return "TextStyle(%s)" % ", ".join(args)


def shadow(v, where, rem):
    items = v if isinstance(v, list) else [v]
    out = []
    for i, s in enumerate(items):
        if not isinstance(s, dict):
            raise TokenError("%s: shadow must be an object" % where)
        out.append("%%PREFIX%%Shadow(color = %s, offsetX = %s, offsetY = %s, blur = %s, spread = %s, inset = %s)" % (
            color(s.get("color", "#000000"), "%s[%d].color" % (where, i)),
            dp(s.get("offsetX", 0), where, rem), dp(s.get("offsetY", 0), where, rem),
            dp(s.get("blur", 0), where, rem), dp(s.get("spread", 0), where, rem),
            "true" if s.get("inset") else "false"))
    USE.add("Shadow")
    return "listOf(%s)" % ", ".join(out)


def border(v, where, rem):
    if not isinstance(v, dict):
        raise TokenError("%s: border must be an object" % where)
    style = v.get("style", "solid")
    if style != "solid":
        warn("%s: border style %r drawn as solid (BorderStroke has no dash)" % (where, style))
    USE.add("BorderStroke")
    return "BorderStroke(%s, %s)" % (dp(v.get("width", 1), where + ".width", rem), color(v.get("color", "#000000"), where + ".color"))


# Kotlin type and converter per DTCG type
TYPES = {
    "color": ("Color", lambda v, w, r: color(v, w)),
    "dimension": ("Dp", dp),
    "number": ("Float", lambda v, w, r: number(v, w)),
    "duration": ("Duration", lambda v, w, r: duration(v, w)),
    "fontWeight": ("FontWeight", lambda v, w, r: font_weight(v, w)),
    "fontFamily": ("String", lambda v, w, r: font_family(v, w)),
    "cubicBezier": ("CubicBezierEasing", lambda v, w, r: cubic(v, w)),
    "typography": ("TextStyle", typography),
    "shadow": ("List<%PREFIX%Shadow>", shadow),
    "border": ("BorderStroke", border),
}

IMPORTS = {
    "Color": "androidx.compose.ui.graphics.Color",
    "ColorSpaces": "androidx.compose.ui.graphics.colorspace.ColorSpaces",
    "dp": "androidx.compose.ui.unit.dp",
    "Dp": "androidx.compose.ui.unit.Dp",
    "sp": "androidx.compose.ui.unit.sp",
    "em": "androidx.compose.ui.unit.em",
    "TextStyle": "androidx.compose.ui.text.TextStyle",
    "FontWeight": "androidx.compose.ui.text.font.FontWeight",
    "CubicBezierEasing": "androidx.compose.animation.core.CubicBezierEasing",
    "BorderStroke": "androidx.compose.foundation.BorderStroke",
    "Duration": "kotlin.time.Duration",
    "milliseconds": "kotlin.time.Duration.Companion.milliseconds",
    "microseconds": "kotlin.time.Duration.Companion.microseconds",
    "Immutable": "androidx.compose.runtime.Immutable",
    "Composable": "androidx.compose.runtime.Composable",
    "ReadOnlyComposable": "androidx.compose.runtime.ReadOnlyComposable",
    "CompositionLocalProvider": "androidx.compose.runtime.CompositionLocalProvider",
    "staticCompositionLocalOf": "androidx.compose.runtime.staticCompositionLocalOf",
}

USE = set()
WARNINGS = []


def warn(msg):
    if msg not in WARNINGS:
        WARNINGS.append(msg)


# ---------------------------------------------------------------- naming

def words(parts):
    out = []
    for p in parts:
        out += [w for w in re.split(r"[^0-9A-Za-z]+", p) if w]
    return out


def camel(parts, top=None):
    ws = words(parts)
    if not ws:
        raise TokenError("empty name from %r" % ".".join(parts))
    name = ws[0][0].lower() + ws[0][1:] + "".join(w[0].upper() + w[1:] for w in ws[1:])
    if name[0].isdigit() or name in KOTLIN_RESERVED:
        if top is None:
            raise TokenError("name %r is not a Kotlin identifier" % name)
        return camel([top] + list(parts))
    return name


def pascal(s):
    c = camel([s])
    return c[0].upper() + c[1:]


# ---------------------------------------------------------------- generation

def kdoc(tok, indent):
    lines = []
    desc = tok.get("$description")
    if isinstance(desc, str) and desc.strip():
        text = " ".join(l.strip() for l in desc.strip().splitlines()).replace("*/", "* /")
        lines.append("%s/** %s */" % (indent, text))
    dep = tok.get("$deprecated")
    if dep:
        msg = dep if isinstance(dep, str) else "Deprecated design token."
        lines.append("%s@Deprecated(%s)" % (indent, json.dumps(msg)))
    return lines


def generate(base_files, mode_files, prefix, rem):
    base = {}
    for f in base_files:
        merge(base, load(f))
    modes = [(name, merge(json.loads(json.dumps(base)), load(f))) for name, f in mode_files] or [("single", base)]
    flats = [(name, flatten(tree, name)) for name, tree in modes]
    order = list(flats[0][1].keys())
    for name, flat in flats[1:]:
        extra = [p for p in flat if p not in flats[0][1]]
        missing = [p for p in flats[0][1] if p not in flat]
        if extra or missing:
            raise TokenError("mode %s does not define the same tokens as mode %s (extra: %s; missing: %s)"
                             % (name, flats[0][0], ", ".join(extra[:5]) or "none", ", ".join(missing[:5]) or "none"))
    resolved = [(name, resolve_all(flat, name)) for name, flat in flats]
    mode_names = [n for n, _ in resolved]
    if mode_files:
        for n in mode_names:
            if not re.fullmatch(r"[a-z][A-Za-z0-9]*", n) or n in KOTLIN_RESERVED:
                raise TokenError("mode name %r must be a lowerCamel identifier" % n)

    groups, skipped = {}, []
    for path in order:
        tok = flats[0][1][path]
        parts = path.split(".")
        if len(parts) < 2:
            raise TokenError("token %s must sit inside a group (the group names the Kotlin object)" % path)
        top, rest = parts[0], parts[1:]
        exprs, ttype = {}, None
        for mname, res in resolved:
            t, v = res[path]
            ttype = t
            if t not in TYPES:
                break
            exprs[mname] = TYPES[t][1](v, path, rem)
        if ttype not in TYPES:
            skipped.append("%s ($type %s)" % (path, ttype))
            continue
        g = groups.setdefault(top, {"const": [], "themed": []})
        member = camel(rest, top)
        kt = TYPES[ttype][0]
        if ttype == "typography":
            fam = None
            for mname, res in resolved:
                v = res[path][1]
                if isinstance(v, dict) and "fontFamily" in v:
                    fam = font_family(v["fontFamily"], path + ".fontFamily")
            if fam:
                g["const"].append((member + "FontFamily", "String", fam, {"$description": "Font family name for %s; resolve it to a FontFamily in the design system." % member}))
        if len(set(exprs.values())) == 1:
            g["const"].append((member, kt, next(iter(exprs.values())), tok))
        else:
            g["themed"].append((member, kt, exprs, tok))

    def p(s):
        return s.replace("%PREFIX%", prefix)

    out, themed, used = [], [], set()
    if "Shadow" in USE:
        USE.add("Dp"); USE.add("Immutable")
        out += ["/** A shadow token. Map it to the platform's shadow API in the design system; Compose's",
                " * Modifier.shadow takes an elevation, not these fields. */",
                "@Immutable",
                "data class %sShadow(" % prefix,
                "    val color: Color,", "    val offsetX: Dp,", "    val offsetY: Dp,",
                "    val blur: Dp,", "    val spread: Dp,", "    val inset: Boolean,", ")", ""]
    for top, g in groups.items():
        for kind in ("const", "themed"):
            names = [m[0] for m in g[kind]]
            dup = sorted({n for n in names if names.count(n) > 1})
            if dup:
                raise TokenError("group %s: these tokens map to the same Kotlin name: %s" % (top, ", ".join(dup)))
        if g["const"]:
            cls = "%s%sTokens" % (prefix, pascal(top))
            if cls in used:
                raise TokenError("two groups map to %s" % cls)
            used.add(cls)
            out.append("object %s {" % cls)
            for member, kt, expr, tok in g["const"]:
                out += kdoc(tok, "    ")
                if kt == "String":
                    out.append("    const val %s: String = %s" % (member, expr))
                else:
                    if kt in ("Dp", "Duration"):
                        USE.add(kt)
                    out.append("    val %s: %s = %s" % (member, p(kt), p(expr)))
            out.append("}")
            out.append("")
        if g["themed"]:
            cls = "%s%sTheme" % (prefix, pascal(top))
            if cls in used:
                raise TokenError("two groups map to %s" % cls)
            used.add(cls)
            themed.append(cls)
            USE.add("Immutable")
            out.append("@Immutable")
            out.append("data class %s(" % cls)
            for member, kt, _, tok in g["themed"]:
                out += kdoc(tok, "    ")
                if kt in ("Dp", "Duration"):
                    USE.add(kt)
                out.append("    val %s: %s," % (member, p(kt)))
            out.append(") {")
            out.append("    companion object {")
            for mname in mode_names:
                out.append("        val %s: %s = %s(" % (mname, cls, cls))
                for member, _, exprs, _ in g["themed"]:
                    out.append("            %s = %s," % (member, p(exprs[mname])))
                out.append("        )")
            out.append("    }")
            out.append("}")
            out.append("")
    if themed:
        USE.update({"Composable", "ReadOnlyComposable", "CompositionLocalProvider", "staticCompositionLocalOf"})
        enum = "%sTokenMode" % prefix
        out.append("/** The token modes, in the order of the mode files. */")
        out.append("enum class %s { %s }" % (enum, ", ".join(pascal(m) for m in mode_names)))
        out.append("")
        for c in themed:
            out.append("val Local%s = staticCompositionLocalOf<%s> {" % (c, c))
            out.append("    error(\"%s is not provided: wrap the content in %sTokenTheme.\")" % (c, prefix))
            out.append("}")
            out.append("")
        out.append("/** Provides every themed token class for [mode] to [content]. */")
        out.append("@Composable")
        out.append("fun %sTokenTheme(mode: %s, content: @Composable () -> Unit) {" % (prefix, enum))
        out.append("    CompositionLocalProvider(")
        for c in themed:
            out.append("        Local%s provides when (mode) {" % c)
            for m in mode_names:
                out.append("            %s.%s -> %s.%s" % (enum, pascal(m), c, m))
            out.append("        },")
        out.append("        content = content,")
        out.append("    )")
        out.append("}")
        out.append("")
        out.append("/** Typed access to the themed tokens of the current composition. */")
        out.append("object %sTokens {" % prefix)
        for c in themed:
            getter = camel([c[len(prefix):]]) if c.startswith(prefix) and len(c) > len(prefix) else camel([c])
            out.append("    val %s: %s" % (getter, c))
            out.append("        @Composable @ReadOnlyComposable get() = Local%s.current" % c)
        out.append("}")
        out.append("")
    return out, skipped, mode_names


def render(body, sources, mode_files, package):
    digest = hashlib.sha256("\n".join(body).rstrip("\n").encode("utf-8")).hexdigest()[:16]
    head = [
        "// GENERATED CODE - DO NOT EDIT BY HAND.",
        "// Generator: %s" % GENERATOR,
        "// Sources: %s" % ", ".join(sources),
    ]
    if mode_files:
        head.append("// Modes: %s" % ", ".join("%s=%s" % (n, f) for n, f in mode_files))
    head += [
        "// Body-SHA256: %s" % digest,
        "// Regenerate from the token files; an edited body fails the audit's DSY-02 check.",
        "@file:Suppress(\"MagicNumber\", \"MaxLineLength\", \"ktlint\")",
        "",
        "package %s" % package,
        "",
    ]
    head += ["import %s" % IMPORTS[k] for k in sorted((k for k in USE if k in IMPORTS), key=lambda k: IMPORTS[k])]
    head += ["", BODY_MARKER, ""]
    return "\n".join(head + body).rstrip("\n") + "\n"


def main(argv):
    import argparse
    ap = argparse.ArgumentParser(prog="tokens-compose.sh")
    ap.add_argument("--out", required=True)
    ap.add_argument("--package", required=True)
    ap.add_argument("--mode", action="append", default=[], help="name=file.json (repeatable)")
    ap.add_argument("--prefix", default="App")
    ap.add_argument("--rem", type=float, default=16.0)
    ap.add_argument("--check", action="store_true")
    ap.add_argument("files", nargs="+")
    a = ap.parse_args(argv)
    if not re.fullmatch(r"[A-Z][A-Za-z0-9]*", a.prefix):
        print("tokens-compose: --prefix must be a PascalCase identifier like App.", file=sys.stderr)
        return 2
    if not re.fullmatch(r"[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)*", a.package):
        print("tokens-compose: --package must be a Kotlin package like com.example.designsystem.tokens.", file=sys.stderr)
        return 2
    if not a.out.endswith(".kt"):
        print("tokens-compose: --out must name a .kt file.", file=sys.stderr)
        return 2
    modes = []
    for m in a.mode:
        if "=" not in m:
            print("tokens-compose: --mode takes name=file.json.", file=sys.stderr)
            return 2
        modes.append(tuple(m.split("=", 1)))
    if len({n for n, _ in modes}) != len(modes):
        print("tokens-compose: a mode name is given twice.", file=sys.stderr)
        return 2
    try:
        body, skipped, mode_names = generate(a.files, modes, a.prefix, a.rem)
    except TokenError as e:
        print("tokens-compose: error: %s" % e, file=sys.stderr)
        return 1
    text = render(body, a.files, modes, a.package)
    for w in WARNINGS:
        print("tokens-compose: warning: %s" % w, file=sys.stderr)
    for s in skipped:
        print("tokens-compose: skipped (type not generated): %s" % s, file=sys.stderr)
    if a.check:
        try:
            with open(a.out, encoding="utf-8") as fh:
                current = fh.read()
        except OSError:
            current = None
        if current != text:
            print("tokens-compose: %s is out of date; regenerate it from the token files." % a.out)
            return 1
        print("tokens-compose: %s is up to date." % a.out)
        return 0
    import os
    if os.path.dirname(a.out):
        os.makedirs(os.path.dirname(a.out), exist_ok=True)
    with open(a.out, "w", encoding="utf-8") as fh:
        fh.write(text)
    print("tokens-compose: wrote %s (modes: %s; %d warnings; %d skipped)" % (a.out, ", ".join(mode_names), len(WARNINGS), len(skipped)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
