"""Check headless provider registration against an installed framework and test Session."""
# SPDX-License-Identifier: GPL-3.0-only
from pathlib import Path
import argparse
import sys

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--framework", type=Path, required=True)
parser.add_argument("--runtime-config", type=Path, required=True)
args = parser.parse_args()
sys.path.insert(0, str(args.framework / "core/python"))
from gxtxt_script_bridge_server import Host

host = Host(args.runtime_config)
host.call("::GX::modulePublicApiActivate", "elec.openfoam_surfacecheck",
          "OPENFOAM_SURFACECHECK_PROVIDER_API_v1")
provider = host.as_dict(host.call("::GX::scientificExecutionDescribe", "elec.openfoam.surfacecheck"))
assert str(provider["version"]) == "0.1.8"
assert str(provider["module_id"]) == "elec.openfoam_surfacecheck"
assert host.as_list(provider["tools"]) == ["elec_openfoam_surfacecheck"]
print("PASS cold CORE Host provider registration")
