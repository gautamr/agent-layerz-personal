"""Generate typed Dart design tokens from W3C DTCG token files (Format Module 2025.10).

Called by tokens-dart.sh; see that file for usage. Standard library only, deterministic: the same
input always gives byte-identical output, so CI can fail on drift with --check.

Model
- Base files are merged in order (later wins); each mode file is merged over the merged base to
  give one token tree per mode. Aliases ("{group.token}") are resolved per mode.
- Within each top-level group, a token whose resolved value differs between modes is *themed*: it
  becomes a field of a ThemeExtension class (`<Prefix><Group>Theme`) with one const instance per
  mode, copyWith and lerp. Every other token is a compile-time constant in
  `abstract final class <Prefix><Group>Tokens`.
- Unsupported types or values are reported and skipped, never guessed. Any error exits 1 and
  writes nothing.
"""
import hashlib
import json
import math
import re
import sys

GENERATOR = "gr-flutter tokens-dart 1.0.0"

DART_RESERVED = {
    "abstract", "as", "assert", "async", "await", "base", "break", "case", "catch", "class",
    "const", "continue", "covariant", "default", "deferred", "do", "dynamic", "else", "enum",
    "export", "extends", "extension", "external", "factory", "false", "final", "finally", "for",
    "Function", "get", "hide", "if", "implements", "import", "in", "interface", "is", "late",
    "library", "mixin", "new", "null", "of", "on", "operator", "part", "required", "rethrow",
    "return", "sealed", "set", "show", "static", "super", "switch", "sync", "this", "throw",
    "true", "try", "type", "typedef", "var", "void", "when", "while", "with", "yield",
    # members every generated class already has
    "copyWith", "lerp", "type", "hashCode", "runtimeType", "toString", "noSuchMethod",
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
    "extra-black": 900, "ultra-black": 900,
}

# Flutter 3.50 deprecates the framework's material.dart; new apps import package:material_ui.
MATERIAL_IMPORTS = {
    "material_ui": "package:material_ui/material_ui.dart",
    "framework": "package:flutter/material.dart",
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


# ---------------------------------------------------------------- value conversion

def num_lit(x):
    x = float(x)
    if not math.isfinite(x):
        raise TokenError("non-finite number")
    s = repr(round(x, 6))
    if "e" in s or "E" in s:
        s = "%.6f" % x
    return s if "." in s else s + ".0"


def channel(x):
    """0..1 to 0..255, rounding half up (Python's round() rounds half to even)."""
    return max(0, min(255, int(math.floor(float(x) * 255 + 0.5))))


def hex_color(s, where):
    h = s.strip().lstrip("#")
    if not re.fullmatch(r"[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8}", h):
        raise TokenError("%s: %r is not a hex colour" % (where, s))
    if len(h) in (3, 4):
        h = "".join(c * 2 for c in h)
    rgb, a = h[:6], (h[6:] if len(h) == 8 else "ff")
    return "Color(0x%s%s)" % (a.upper(), rgb.upper())


def color(v, where):
    if isinstance(v, str):
        return hex_color(v, where)
    if isinstance(v, dict):
        space = v.get("colorSpace")
        comps = v.get("components")
        alpha = v.get("alpha", 1)
        if space == "srgb" and isinstance(comps, list) and len(comps) == 3 and all(isinstance(c, (int, float)) for c in comps):
            r, g, b = (channel(c) for c in comps)
            a = channel(alpha)
            return "Color(0x%02X%02X%02X%02X)" % (a, r, g, b)
        if space == "display-p3" and isinstance(comps, list) and len(comps) == 3 and all(isinstance(c, (int, float)) for c in comps):
            return ("Color.from(alpha: %s, red: %s, green: %s, blue: %s, colorSpace: ui.ColorSpace.displayP3)"
                    % (num_lit(alpha), num_lit(comps[0]), num_lit(comps[1]), num_lit(comps[2])))
        if isinstance(v.get("hex"), str):
            warn("%s: colour space %r is not generated exactly; using its hex fallback" % (where, space))
            out = hex_color(v["hex"], where)
            if alpha != 1:
                a = channel(alpha)
                out = "Color(0x%02X%s)" % (a, out[10:16])
            return out
        raise TokenError("%s: colour space %r without a hex fallback is not supported" % (where, space))
    raise TokenError("%s: unsupported colour value %r" % (where, v))


def dimension(v, where, rem):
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
        return num_lit(val)
    if unit == "rem":
        return num_lit(float(val) * rem)
    raise TokenError("%s: unit %r is not supported (px or rem)" % (where, unit))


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
    us = round(val * (1_000_000 if unit == "s" else 1000)) if unit in ("s", "ms") else None
    if us is None:
        raise TokenError("%s: unit %r is not supported (ms or s)" % (where, unit))
    if us % 1000 == 0:
        return "Duration(milliseconds: %d)" % (us // 1000)
    return "Duration(microseconds: %d)" % us


def font_weight(v, where):
    if isinstance(v, str):
        key = v.strip().lower().replace(" ", "-").replace("_", "-")
        if key not in FONT_WEIGHT_NAMES:
            raise TokenError("%s: unknown font weight %r" % (where, v))
        n = FONT_WEIGHT_NAMES[key]
    elif isinstance(v, (int, float)) and not isinstance(v, bool) and 1 <= v <= 1000:
        n = v
    else:
        raise TokenError("%s: unsupported font weight %r" % (where, v))
    w = int(min(900, max(100, round(float(n) / 100) * 100)))
    if w != n:
        warn("%s: font weight %s rounded to w%d (Flutter's named weights)" % (where, n, w))
    return "FontWeight.w%d" % w


def font_family(v, where):
    if isinstance(v, list) and v and all(isinstance(x, str) for x in v):
        return json.dumps(v[0]), [json.dumps(x) for x in v[1:]]
    if isinstance(v, str):
        return json.dumps(v), []
    raise TokenError("%s: unsupported font family %r" % (where, v))


def cubic(v, where):
    if isinstance(v, list) and len(v) == 4 and all(isinstance(x, (int, float)) for x in v):
        if not (0 <= v[0] <= 1 and 0 <= v[2] <= 1):
            raise TokenError("%s: cubicBezier x values must be within [0, 1]" % where)
        return "Cubic(%s)" % ", ".join(num_lit(x) for x in v)
    raise TokenError("%s: unsupported cubicBezier %r" % (where, v))


def number(v, where):
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        return num_lit(v)
    raise TokenError("%s: unsupported number %r" % (where, v))


def typography(v, where, rem):
    if not isinstance(v, dict):
        raise TokenError("%s: typography must be an object" % where)
    args = []
    if "fontFamily" in v:
        fam, fallback = font_family(v["fontFamily"], where + ".fontFamily")
        args.append("fontFamily: %s" % fam)
        if fallback:
            args.append("fontFamilyFallback: <String>[%s]" % ", ".join(fallback))
    size = None
    if "fontSize" in v:
        size = dimension(v["fontSize"], where + ".fontSize", rem)
        args.append("fontSize: %s" % size)
    if "fontWeight" in v:
        args.append("fontWeight: %s" % font_weight(v["fontWeight"], where + ".fontWeight"))
    if "letterSpacing" in v:
        args.append("letterSpacing: %s" % dimension(v["letterSpacing"], where + ".letterSpacing", rem))
    if "lineHeight" in v:
        lh = v["lineHeight"]
        if isinstance(lh, (int, float)) and not isinstance(lh, bool):
            args.append("height: %s" % num_lit(lh))
        else:
            px = float(dimension(lh, where + ".lineHeight", rem))
            if size is None:
                raise TokenError("%s: a lineHeight dimension needs a fontSize" % where)
            args.append("height: %s" % num_lit(px / float(size)))
    return "TextStyle(%s)" % ", ".join(args)


def shadow(v, where, rem):
    items = v if isinstance(v, list) else [v]
    out = []
    for i, s in enumerate(items):
        if not isinstance(s, dict):
            raise TokenError("%s: shadow must be an object" % where)
        if s.get("inset"):
            raise TokenError("%s: inset shadows have no Flutter BoxShadow equivalent" % where)
        out.append("BoxShadow(color: %s, offset: Offset(%s, %s), blurRadius: %s, spreadRadius: %s)" % (
            color(s.get("color", "#000000"), "%s[%d].color" % (where, i)),
            dimension(s.get("offsetX", 0), where, rem), dimension(s.get("offsetY", 0), where, rem),
            dimension(s.get("blur", 0), where, rem), dimension(s.get("spread", 0), where, rem)))
    return "<BoxShadow>[%s]" % ", ".join(out)


def border(v, where, rem):
    if not isinstance(v, dict):
        raise TokenError("%s: border must be an object" % where)
    style = v.get("style", "solid")
    if style != "solid":
        warn("%s: border style %r drawn as solid (BorderSide has no dash)" % (where, style))
    return "BorderSide(color: %s, width: %s)" % (
        color(v.get("color", "#000000"), where + ".color"), dimension(v.get("width", 1), where + ".width", rem))


# Dart type, converter, lerp expression template ({a}, {b}, {t})
TYPES = {
    "color": ("Color", lambda v, w, r: color(v, w), "Color.lerp({a}, {b}, {t})!"),
    "dimension": ("double", lambda v, w, r: dimension(v, w, r), "ui.lerpDouble({a}, {b}, {t})!"),
    "number": ("double", lambda v, w, r: number(v, w), "ui.lerpDouble({a}, {b}, {t})!"),
    "duration": ("Duration", lambda v, w, r: duration(v, w), "{t} < 0.5 ? {a} : {b}"),
    "fontWeight": ("FontWeight", lambda v, w, r: font_weight(v, w), "FontWeight.lerp({a}, {b}, {t})!"),
    "fontFamily": ("String", lambda v, w, r: font_family(v, w)[0], "{t} < 0.5 ? {a} : {b}"),
    "cubicBezier": ("Cubic", lambda v, w, r: cubic(v, w), "{t} < 0.5 ? {a} : {b}"),
    "typography": ("TextStyle", typography, "TextStyle.lerp({a}, {b}, {t})!"),
    "shadow": ("List<BoxShadow>", shadow, "BoxShadow.lerpList({a}, {b}, {t})!"),
    "border": ("BorderSide", border, "BorderSide.lerp({a}, {b}, {t})"),
}

WARNINGS = []


def warn(msg):
    if msg not in WARNINGS:
        WARNINGS.append(msg)


# ---------------------------------------------------------------- naming

def camel(parts):
    words = []
    for p in parts:
        words += [w for w in re.split(r"[^0-9A-Za-z]+", p) if w]
    if not words:
        raise TokenError("empty name from %r" % ".".join(parts))
    name = words[0][0].lower() + words[0][1:] + "".join(w[0].upper() + w[1:] for w in words[1:])
    if name[0].isdigit() or name in DART_RESERVED:
        name = "$" + name
    return name


def pascal(s):
    c = camel([s]).lstrip("$")
    return c[0].upper() + c[1:]


# ---------------------------------------------------------------- generation

def doc(tok, indent):
    lines = []
    desc = tok.get("$description")
    if isinstance(desc, str) and desc.strip():
        for line in desc.strip().splitlines():
            lines.append("%s/// %s" % (indent, line.strip()))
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
    for n in (mode_names if mode_files else []):
        if not re.fullmatch(r"[a-z][A-Za-z0-9]*", n) or n in DART_RESERVED:
            raise TokenError("mode name %r must be a lowerCamel Dart identifier" % n)

    groups = {}  # top -> {"const": [(member, type, expr, tok)], "themed": [(member, type, {mode: expr}, tok)]}
    skipped = []
    for path in order:
        tok = flats[0][1][path]
        parts = path.split(".")
        if len(parts) < 2:
            raise TokenError("token %s must sit inside a group (the group names the Dart class)" % path)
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
        member = camel(rest)
        dart_type, _, lerp = TYPES[ttype]
        if len(set(exprs.values())) == 1:
            g["const"].append((member, dart_type, next(iter(exprs.values())), tok))
        else:
            g["themed"].append((member, dart_type, exprs, tok, lerp))

    out = []
    themed_classes = []
    used = set()
    for top, g in groups.items():
        for kind in ("const", "themed"):
            names = [m[0] for m in g[kind]]
            dup = sorted({n for n in names if names.count(n) > 1})
            if dup:
                raise TokenError("group %s: these tokens map to the same Dart name: %s" % (top, ", ".join(dup)))
        if g["const"]:
            cls = "%s%sTokens" % (prefix, pascal(top))
            if cls in used:
                raise TokenError("two groups map to class %s" % cls)
            used.add(cls)
            out.append("abstract final class %s {" % cls)
            for member, dart_type, expr, tok in g["const"]:
                out += doc(tok, "  ")
                out.append("  static const %s %s = %s;" % (dart_type, member, expr))
            out.append("}")
            out.append("")
        if g["themed"]:
            cls = "%s%sTheme" % (prefix, pascal(top))
            if cls in used:
                raise TokenError("two groups map to class %s" % cls)
            used.add(cls)
            themed_classes.append(cls)
            fields = g["themed"]
            out.append("@immutable")
            out.append("final class %s extends ThemeExtension<%s> {" % (cls, cls))
            out.append("  const %s({%s});" % (cls, ", ".join("required this.%s" % f[0] for f in fields)))
            out.append("")
            for mname in mode_names:
                out.append("  static const %s %s = %s(" % (cls, mname, cls))
                for member, _, exprs, _, _ in fields:
                    out.append("    %s: %s," % (member, exprs[mname]))
                out.append("  );")
                out.append("")
            for member, dart_type, _, tok, _ in fields:
                out += doc(tok, "  ")
                out.append("  final %s %s;" % (dart_type, member))
            out.append("")
            out.append("  @override")
            out.append("  %s copyWith({%s}) => %s(" % (cls, ", ".join("%s? %s" % (f[1], f[0]) for f in fields), cls))
            for member, *_ in fields:
                out.append("        %s: %s ?? this.%s," % (member, member, member))
            out.append("      );")
            out.append("")
            out.append("  @override")
            out.append("  %s lerp(covariant %s? other, double t) {" % (cls, cls))
            out.append("    if (other == null) return this;")
            out.append("    return %s(" % cls)
            for member, _, _, _, lerp in fields:
                out.append("      %s: %s," % (member, lerp.format(a=member, b="other." + member, t="t")))
            out.append("    );")
            out.append("  }")
            out.append("}")
            out.append("")

    if themed_classes:
        out.append("/// Every themed token class for one mode; pass to `ThemeData(extensions: ...)`.")
        out.append("abstract final class %sTokenThemes {" % prefix)
        for mname in mode_names:
            out.append("  static const List<ThemeExtension<dynamic>> %s = <ThemeExtension<dynamic>>[%s];"
                       % (mname, ", ".join("%s.%s" % (c, mname) for c in themed_classes)))
        out.append("}")
        out.append("")
        out.append("/// Typed access to the themed tokens of the nearest [Theme].")
        out.append("extension %sTokenContext on BuildContext {" % prefix)
        for c in themed_classes:
            getter = camel([c[len(prefix):]]) if c.startswith(prefix) and len(c) > len(prefix) else camel([c])
            out.append("  %s get %s => Theme.of(this).extension<%s>() ?? _missingTokens<%s>();" % (c, getter, c, c))
        out.append("}")
        out.append("")
        out.append("Never _missingTokens<T>() => throw StateError(")
        out.append("    '$T is not registered: add %sTokenThemes.<mode> to ThemeData.extensions.');" % prefix)
        out.append("")

    return out, skipped, mode_names


def render(body, sources, mode_files, prefix, material):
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
        "",
        "// ignore_for_file: type=lint",
        "// dart format off",
        "",
    ] + (["import 'dart:ui' as ui;", ""] if any("ui." in line for line in body) else []) + [
        "import 'package:flutter/widgets.dart';",
        "import '%s';" % MATERIAL_IMPORTS[material],
        "",
        BODY_MARKER,
        "",
    ]
    return "\n".join(head + body).rstrip("\n") + "\n"


def main(argv):
    import argparse
    p = argparse.ArgumentParser(prog="tokens-dart.sh", add_help=True)
    p.add_argument("--out", required=True)
    p.add_argument("--mode", action="append", default=[], help="name=file.json (repeatable)")
    p.add_argument("--prefix", default="App")
    p.add_argument("--rem", type=float, default=16.0)
    p.add_argument("--check", action="store_true")
    p.add_argument("--material", choices=sorted(MATERIAL_IMPORTS), default="material_ui")
    p.add_argument("files", nargs="+")
    a = p.parse_args(argv)
    if not re.fullmatch(r"[A-Z][A-Za-z0-9]*", a.prefix):
        print("tokens-dart: --prefix must be a PascalCase identifier like App.", file=sys.stderr)
        return 2
    if not a.out.endswith(".dart"):
        print("tokens-dart: --out must name a .dart file.", file=sys.stderr)
        return 2
    modes = []
    for m in a.mode:
        if "=" not in m:
            print("tokens-dart: --mode takes name=file.json.", file=sys.stderr)
            return 2
        name, f = m.split("=", 1)
        modes.append((name, f))
    if len({n for n, _ in modes}) != len(modes):
        print("tokens-dart: a mode name is given twice.", file=sys.stderr)
        return 2
    try:
        body, skipped, mode_names = generate(a.files, modes, a.prefix, a.rem)
    except TokenError as e:
        print("tokens-dart: error: %s" % e, file=sys.stderr)
        return 1
    text = render(body, a.files, modes, a.prefix, a.material)
    for w in WARNINGS:
        print("tokens-dart: warning: %s" % w, file=sys.stderr)
    for s in skipped:
        print("tokens-dart: skipped (type not generated): %s" % s, file=sys.stderr)
    if a.check:
        try:
            with open(a.out, encoding="utf-8") as fh:
                current = fh.read()
        except OSError:
            current = None
        if current != text:
            print("tokens-dart: %s is out of date; regenerate it from the token files." % a.out)
            return 1
        print("tokens-dart: %s is up to date." % a.out)
        return 0
    import os
    if os.path.dirname(a.out):
        os.makedirs(os.path.dirname(a.out), exist_ok=True)
    with open(a.out, "w", encoding="utf-8") as fh:
        fh.write(text)
    print("tokens-dart: wrote %s (modes: %s; %d warnings; %d skipped)" % (a.out, ", ".join(mode_names), len(WARNINGS), len(skipped)))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
