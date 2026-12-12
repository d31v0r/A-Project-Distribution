import os
import sys
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

ROOT = Path(__file__).resolve().parents[2]
HEX = set("0123456789abcdefABCDEF")


def fail(message: str) -> int:
    print(message, file=sys.stderr)
    return 1


def main() -> int:
    raw = os.environ.get("APROJECT_DISTRIBUTION_PUBLIC_KEY", "").strip()
    if len(raw) != 64 or any(char not in HEX for char in raw):
        return fail(
            "APROJECT_DISTRIBUTION_PUBLIC_KEY must be 64 hex characters "
            "(GitHub repository variable)."
        )

    public_key = Ed25519PublicKey.from_public_bytes(bytes.fromhex(raw))
    manifests = sorted((ROOT / "manifests").glob("*.json"))
    if not manifests:
        return fail("No manifests/*.json files found.")

    documents = [ROOT / "catalog" / "index.json", ROOT / "news" / "index.json", *manifests]
    failed = False
    for document in documents:
        relative = document.relative_to(ROOT).as_posix()
        signature_path = document.with_name(document.name + ".sig")
        if not document.is_file():
            print(f"MISSING {relative}", file=sys.stderr)
            failed = True
            continue
        if not signature_path.is_file():
            print(f"MISSING {relative}.sig", file=sys.stderr)
            failed = True
            continue
        signature_hex = signature_path.read_text(encoding="ascii").strip()
        if len(signature_hex) != 128 or any(char not in HEX for char in signature_hex):
            print(f"BAD SIG {relative}.sig", file=sys.stderr)
            failed = True
            continue
        try:
            public_key.verify(bytes.fromhex(signature_hex), document.read_bytes())
        except InvalidSignature:
            print(f"FAIL {relative}", file=sys.stderr)
            failed = True
            continue
        print(f"OK {relative}")

    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
