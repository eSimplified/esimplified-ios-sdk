import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DUMP = ROOT / "api" / "EsimplifiedSDK.api"


def normalized(declaration):
    text = " ".join(declaration.split())
    text = re.sub(r"\b(?:any|borrowing|consuming)\s+", "", text)
    text = text.replace("@Sendable ", "")
    text = re.sub(r"\((\w+)\)\?", r"\1?", text)
    text = re.sub(r"\b(?:\w+(?:<[^<>]*>)?\.)+(?=[A-Z])", "", text)
    return text


def current():
    result = subprocess.run(
        ["swift", "package", "dump-symbol-graph", "--minimum-access-level", "public"],
        cwd=ROOT, capture_output=True, text=True, check=True,
    )
    folder = re.search(r"Files written to (.+)", result.stdout + result.stderr).group(1).strip()
    lines = set()
    for path in Path(folder).glob("EsimplifiedSDK*.symbols.json"):
        for symbol in json.loads(path.read_text())["symbols"]:
            if "::SYNTHESIZED::" in symbol["identifier"]["precise"] or symbol["kind"]["identifier"] == "swift.extension":
                continue
            where = ".".join(symbol["pathComponents"])
            declaration = "".join(part["spelling"] for part in symbol.get("declarationFragments", []))
            lines.add(f"{where}: {normalized(declaration)}")
    return "\n".join(sorted(lines)) + "\n"


if __name__ == "__main__":
    text = current()
    if "--write" in sys.argv:
        DUMP.parent.mkdir(exist_ok=True)
        DUMP.write_text(text)
        print(f"Wrote {DUMP}")
    elif DUMP.exists() and DUMP.read_text() == text:
        print("Public API matches api/EsimplifiedSDK.api")
    else:
        old = DUMP.read_text().splitlines() if DUMP.exists() else []
        new = text.splitlines()
        for line in sorted(set(old) - set(new)):
            print(f"- {line}")
        for line in sorted(set(new) - set(old)):
            print(f"+ {line}")
        sys.exit("The public API changed. Run: python3 scripts/public-api.py --write, and update SDK_API_REFERENCE.md, README.md and the integration guide to match.")
