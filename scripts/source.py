"""Fabrique la source que lit BariStore : python3 source.py <ipa> <version> <build> <depot> <notes>"""
import hashlib
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

VERSION = re.compile(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)")


def source(ipa: Path, version: str, build: str, depot: str, notes: str, date: str) -> dict:
    # BariStore compare les versions en X.Y.Z : une autre forme ne serait jamais proposée.
    if not VERSION.fullmatch(version):
        raise ValueError(f"version attendue en X.Y.Z, reçue : {version!r}")
    contenu = ipa.read_bytes()
    return {
        "name": "Souvenirs",
        "identifier": "re.souvenirs.source",
        "apps": [{
            "name": "Souvenirs",
            "bundleIdentifier": "re.souvenirs.quotidien",
            "developerName": "Usage personnel",
            "subtitle": "Un moment par jour, une vidéo par mois",
            "localizedDescription": "Un tap pour une photo, un appui long pour un clip, une vidéo à la fin du mois.",
            "iconURL": f"https://raw.githubusercontent.com/{depot}/main/icone.png",
            "tintColor": "2A3FA8",
            "category": "photo-video",
            # BariStore ne lit que la première version.
            "versions": [{
                "version": version,
                "buildVersion": build,
                "date": date,
                "localizedDescription": notes,
                "downloadURL": f"https://github.com/{depot}/releases/download/v{version}/Souvenirs.ipa",
                "size": len(contenu),
                "sha256": hashlib.sha256(contenu).hexdigest(),
                "minOSVersion": "17.4",
            }],
        }],
    }


if __name__ == "__main__":
    ipa, version, build, depot, notes = sys.argv[1:]
    date = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    texte = Path(notes).read_text(encoding="utf-8").strip()
    sys.stdout.write(json.dumps(source(Path(ipa), version, build, depot, texte, date)) + "\n")
