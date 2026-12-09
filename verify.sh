#!/usr/bin/env bash
# Regenerates the Xcode project, builds the macOS app, and runs the StuntCore
# Swift Testing package. Run this on a Mac with Xcode 27 and XcodeGen.
set -euo pipefail

root="$(cd "$(dirname "$0")" && pwd)"
cd "$root"

# StuntCore types are not visible unless the file imports the module. Catch that
# before xcodebuild, including on a machine with no Xcode.
types="$(
  grep -hE '^public (struct|enum|class|typealias) ' Packages/StuntCore/Sources/StuntCore/*.swift \
    | sed -E 's/^public (struct|enum|class|typealias) ([A-Za-z0-9_]+).*/\2/' \
    | sort -u
)"
import_errors=0
for file in App/*.swift; do
  if grep -qE '^import StuntCore$' "$file"; then
    continue
  fi
  for name in $types; do
    if grep -qE "\\b${name}\\b" "$file"; then
      echo "error: $file uses StuntCore type $name without 'import StuntCore'" >&2
      import_errors=1
    fi
  done
done
if [[ "$import_errors" -ne 0 ]]; then
  exit 1
fi

# Swift 6 requires explicit `self` when an escaping closure captures a class
# property. Logger interpolations are such closures; swiftc -parse does not
# typecheck, so it cannot see this. Flag the same pattern in class closures.
python3 - <<'PY'
import re
import sys
from pathlib import Path

keywords = {
    "if", "let", "var", "self", "true", "false", "nil", "return", "guard",
    "in", "for", "while", "switch", "case", "default", "where", "as", "is",
    "try", "await", "throw", "throws", "some", "any", "Self", "Type",
}
# Class members sit at one indent. Locals are indented further, so they are not members.
member_re = re.compile(
    r"^    (?! )(?P<head>(?:@\w+(?:\([^)]*\))?[ \t]+)*)"
    r"(?P<mods>(?:(?:public|private|fileprivate|internal|open|final|override|lazy|weak|unowned)"
    r"(?:\s*\(\s*set\s*\))?[ \t]+)*)"
    r"(?:var|let|func)[ \t]+(?P<name>[A-Za-z_][A-Za-z0-9_]*)",
    re.M,
)
func_re = re.compile(
    r"^    (?:(?:public|private|fileprivate|internal|open|final|override|static)[ \t]+)*func\b[^{]*\{",
    re.M,
)
class_re = re.compile(
    r"^(?:(?:public|private|fileprivate|internal|open|final)[ \t]+)*class[ \t]+[A-Za-z_][A-Za-z0-9_]*[^{]*\{",
    re.M,
)
local_re = re.compile(
    r"\b(?:let|var)\s+([A-Za-z_][A-Za-z0-9_]*)"
    r"|\bfor\s+(?:\([^)]*\)|([A-Za-z_][A-Za-z0-9_]*))\s+in\b"
)
param_re = re.compile(r"(?:_|\w+)\s+([A-Za-z_][A-Za-z0-9_]*)\s*:")
logger_re = re.compile(r"\blogger\s*\.\s*(?:info|debug|error|warning|notice|log|trace|critical|fault)\s*\(")
closure_re = re.compile(
    r"\bTask(?:\s*@\w+)?\s*\{"
    r"|\{\s*\[(?:weak|unowned|unowned\(unsafe\))\s+self[^\]]*\]"
)


def match_span(text, open_at, open_ch, close_ch):
    depth = 0
    i = open_at
    while i < len(text):
        ch = text[i]
        if ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return None


def class_bodies(text):
    for match in class_re.finditer(text):
        end = match_span(text, match.end() - 1, "{", "}")
        if end is not None:
            yield match.start(), text[match.start() : end + 1]


def members_of(body):
    found = set()
    for match in member_re.finditer(body):
        head = match.group("head") + match.group("mods")
        if re.search(r"\bstatic\b", head):
            continue
        found.add(match.group("name"))
    return found


def locals_of(function_text):
    names = set()
    signature_end = function_text.find("{")
    signature = function_text[:signature_end if signature_end >= 0 else len(function_text)]
    names.update(param_re.findall(signature))
    for match in local_re.finditer(function_text):
        names.update(name for name in match.groups() if name)
    return names


def interpolations(text):
    pieces = []
    i = 0
    while True:
        start = text.find("\\(", i)
        if start < 0:
            break
        end = match_span(text, start + 1, "(", ")")
        if end is None:
            break
        pieces.append((start, text[start + 2 : end]))
        i = end + 1
    return pieces


def bare_members(expr, members, locals_):
    hits = []
    for match in re.finditer(r"\b([A-Za-z_][A-Za-z0-9_]*)\b", expr):
        name = match.group(1)
        if name in keywords or name in locals_ or name not in members:
            continue
        before = expr[: match.start()].rstrip()
        if before.endswith("."):
            continue
        after = expr[match.end() :].lstrip()
        if after.startswith(":"):
            continue
        hits.append(name)
    return hits


def enclosing_function(body, index):
    best = None
    for match in func_re.finditer(body):
        end = match_span(body, match.end() - 1, "{", "}")
        if end is None or not (match.start() <= index <= end):
            continue
        if best is None or (end - match.start()) < (best[1] - best[0]):
            best = (match.start(), end)
    if best is None:
        return body
    return body[best[0] : best[1] + 1]


errors = []
for path in sorted(Path("App").glob("*.swift")):
    text = path.read_text()
    for origin, body in class_bodies(text):
        owned = members_of(body)
        regions = []
        for match in logger_re.finditer(body):
            end = match_span(body, match.end() - 1, "(", ")")
            if end is None:
                continue
            call = body[match.start() : end + 1]
            base = match.start()
            for rel, expr in interpolations(call):
                regions.append((base + rel, expr, True))
        for match in closure_re.finditer(body):
            brace = body.find("{", match.start())
            end = match_span(body, brace, "{", "}")
            if end is None:
                continue
            regions.append((brace, body[brace : end + 1], False))
        for index, expr, interpolation_only in regions:
            locals_ = locals_of(enclosing_function(body, index))
            if interpolation_only:
                chunks = [expr]
            else:
                chunks = [re.sub(r"//.*?$", "", expr, flags=re.M)]
            for chunk in chunks:
                for name in bare_members(chunk, owned, locals_):
                    line = text[: origin + index].count("\n") + 1
                    errors.append(f"{path}:{line}: class closure uses '{name}' without 'self.'")

if errors:
    print("\n".join(errors), file=sys.stderr)
    sys.exit(1)
PY

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "error: xcodegen is not installed. Install it with: brew install xcodegen" >&2
  exit 1
fi
if ! command -v xcodebuild >/dev/null 2>&1; then
  echo "error: xcodebuild is not available. Run this script on a Mac with Xcode." >&2
  exit 1
fi

xcodegen generate

xcodebuild \
  -project NeonStuntArena.xcodeproj \
  -scheme NeonStuntArena \
  -destination 'platform=macOS' \
  -configuration Debug \
  CODE_SIGNING_ALLOWED=NO \
  build

if command -v swift >/dev/null 2>&1; then
  swift test --package-path Packages/StuntCore
elif command -v xcrun >/dev/null 2>&1; then
  xcrun swift test --package-path Packages/StuntCore
else
  echo "error: swift is not on PATH. Install a Swift toolchain or use Xcode's." >&2
  exit 1
fi
