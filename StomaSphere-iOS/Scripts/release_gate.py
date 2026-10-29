"""Verify recorded human approvals before distribution. Never creates approvals."""
import hashlib
import json
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
clinical_files = sorted((root / "StomaSphere").rglob("*.swift"))
digest = hashlib.sha256()
for path in clinical_files:
    digest.update(str(path.relative_to(root)).encode() + b"\0" + path.read_bytes() + b"\0")
content_hash = digest.hexdigest()
if "--content-hash" in sys.argv:
    print(content_hash)
    raise SystemExit(0)
review = json.loads((root / "release/review.json").read_text())
problems = []
for name in ["clinical", "physical_device", "accessibility", "signed_distribution", "privacy_and_metadata"]:
    item = review[name]
    if item.get("approved") is not True or not item.get("reviewer") or not item.get("date"):
        problems.append(f"{name}: human approval is missing")
    evidence = (root / item.get("evidence", "")).resolve()
    if not evidence.is_relative_to(root) or not evidence.is_file():
        problems.append(f"{name}: review evidence file is missing")
if review["clinical"].get("content_sha256") != content_hash:
    problems.append("clinical: approval does not match the current content")
if problems:
    print("DISTRIBUTION BLOCKED\n" + "\n".join(problems))
    raise SystemExit(1)
print("Recorded review gates passed. Confirm approvals cover the exact signed build before uploading.")
