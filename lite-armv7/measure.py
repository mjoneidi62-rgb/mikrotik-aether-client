#!/usr/bin/env python3
"""Measure a Docker export tar, not a fictional registry compression figure."""
import argparse
import gzip
import json
import os
import shutil
import tarfile
from pathlib import Path

MIB = 1024**2
p = argparse.ArgumentParser()
p.add_argument("tar", type=Path)
p.add_argument("--limit-mib", type=float, default=40)
p.add_argument("--free-mib", type=float, default=0)
p.add_argument("--image-bytes", type=int, required=True)
p.add_argument("--output", type=Path, default=Path("size-report.json"))
a = p.parse_args()
if not (0 < a.limit_mib <= 40 and a.free_mib >= 0 and a.image_bytes >= 0):
    p.error("Expected positive limit <=40 MiB, nonnegative free MiB and image bytes")
with tarfile.open(a.tar, "r:") as t:
    files = [m for m in t if m.isfile()]
    contents = sum(m.size for m in files)
    largest = sorted(files, key=lambda x: x.size, reverse=True)[:12]
tar_size = a.tar.stat().st_size
gz = a.tar.with_suffix(".tar.gz")
with a.tar.open("rb") as src, gz.open("wb") as raw:
    with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0) as out:
        shutil.copyfileobj(src, out)
gz_size = gz.stat().st_size
# Conservative size gate: maximum of raw rootfs tar and aggregate image size.
gate = max(tar_size, a.image_bytes)
peak_proxy = gate + gz_size
result = {
    "regular_file_bytes": contents,
    "rootfs_tar_bytes": tar_size,
    "rootfs_gzip_bytes_not_registry_layers": gz_size,
    "docker_image_size_bytes": a.image_bytes,
    "gate_mib": round(gate / MIB, 2),
    "limit_mib": a.limit_mib,
    "estimated_download_plus_extract_mib": round(peak_proxy / MIB, 2),
    "estimated_remaining_at_peak_mib": round(a.free_mib - peak_proxy / MIB, 2) if a.free_mib > 0 else None,
    "size_pass": gate < a.limit_mib * MIB,
    "largest_regular_files": [{"path": m.name, "bytes": m.size} for m in largest],
}
a.output.write_text(json.dumps(result, indent=2) + "\n")
print(json.dumps(result, indent=2))
if not result["size_pass"]:
    raise SystemExit("RootFS size target not met; do not publish or install.")
if a.free_mib > 0 and peak_proxy > (a.free_mib - 20) * MIB:
    raise SystemExit("Estimated peak would leave less than 20 MiB; review before install.")
