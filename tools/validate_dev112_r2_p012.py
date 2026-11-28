#!/usr/bin/env python3
"""Read-only metadata and part-integrity validation for the DEV112-r2 P012 release."""
from pathlib import Path
import argparse,hashlib,json

def sha(file):
    with file.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()

def verify(repository,assets=None):
    p=repository/"patches/dev112/DEV112-P012"
    m=json.loads((p/"MANIFEST.json").read_text())
    b=json.loads((p/"P011_BIS_BASELINE_FILES.json").read_text())
    a=json.loads((p/"P012_SOURCE_FILES.json").read_text())
    id=json.loads((p/"BUILD_IDENTITY.json").read_text())
    packet=json.loads((p/"PACKAGE_ACCEPTANCE.json").read_text())
    deposit=json.loads((p/"DEPOSIT_ACCEPTANCE.json").read_text())
    assert m["patch"]==id["release"]=="DEV112-P012"
    assert m["accepted_source_commit"]==id["source_commit"]==packet["commit"]
    assert m["required_baseline"]=="exact accepted DEV112-P011-bis"
    assert m["baseline_source_sha256"]==id["baseline_source_archive_sha256"]
    assert m["original_delivery_sha256"]==deposit["archive_sha256"]
    assert m["source_inventory_count"]==len(a)==18939
    assert len(b)==6612
    assert m["changed_existing"]==618
    assert m["added"]==12327
    assert len({k for k,v in a.items() if b.get(k)!=v})==12945
    assert not (set(b)-set(a))
    assert deposit["status"]=="DEPOSITED_AND_READ_BACK"
    assert packet["status"]=="PASS_EXACT_FINAL_PACKET_TRANSACTION_QUALIFICATION"
    assert not m["installed"] and not m["activated"]
    assert sha(p/"PACKAGE_FILES.json")==m["package_manifest_sha256"]
    assert sha(p/"ATOMIC_MANIFEST.json")==packet["atomic_manifest"]["sha256"]
    for name in ("SHA256SUMS","SHA256SUMS.complete"):
        assert (p/name).is_file()
    assert m["original_delivery_sha256"] in (p/"SHA256SUMS.complete").read_text()
    if assets is not None:
        expected=m["archive_parts"]
        assert set(x["filename"] for x in expected)<=set(z.name for z in assets.iterdir())
        for item in expected:
            f=assets/item["filename"]
            assert f.stat().st_size==item["bytes"],item["filename"]
            assert sha(f)==item["sha256"],item["filename"]
            print("PASS_ASSET",item["filename"],flush=True)
        h=hashlib.sha256()
        for item in m["archive_parts"]:
            with (assets/item["filename"]).open("rb") as src:
                while chunk:=src.read(16*1024*1024):h.update(chunk)
        assert h.hexdigest()==m["original_delivery_sha256"]
        print("PASS_EXACT_CONCATENATION",h.hexdigest(),flush=True)
    print("PASS_DEV112_P012_ACCEPTED",m["source_inventory_count"],"final files; 12,945 changes",flush=True)

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repository",type=Path,required=True)
    p.add_argument("--assets",type=Path)
    args=p.parse_args()
    verify(args.repository,args.assets)
