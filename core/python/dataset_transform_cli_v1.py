#!/usr/bin/env python3
"""Public CORE transport for standard-module Dataset Transform execution.

The JSON request contains logical Dataset/Variable IDs and a Transform
Manifest. This executable owns framework bootstrap and publication; consumers
never inspect canonical payload paths or construct their own Dataset writers.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import argparse
import json
from pathlib import Path
import sys
from gxtxt_script_bridge_server import Host
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from script_bindings.dataset_transform import invoke

def preview(host, manifest):
    """Bounded read-only view of the same CORE plan used by execute.

    Each split part uses its own logical view. No publication writer is
    opened, no Dataset is registered, and no plan token crosses processes.
    """
    plan = host.as_dict(host.call("::GX::datasetTransformPlan", host.session, manifest))
    token = plan["plan_id"]
    try:
        normalized = host.as_dict(plan["manifest"])
        output = host.as_dict(normalized["output"])
        descriptors = [host.as_dict(v) for v in host.as_list(plan["variables"])]
        schema_limit, sample_column_limit = 512, 24
        def display(text, limit):
            text = str(text)
            return text if len(text) <= limit else text[:limit] + "…"
        specs = [
            {"id":str(v["variable_id"]), "label":display(v.get("display_label",v.get("name",v["variable_id"])),160),
             "dtype":str(v["dtype"]), "unit":display(v.get("unit",""),120)}
            for v in descriptors[:schema_limit]
        ]
        if "member_outputs" in output:
            mapping = host.as_dict(output["member_outputs"])
            counts = host.as_dict(plan["family_parts"])
            targets = [(str(member),str(target),int(counts[member])) for member,target in mapping.items()]
        else:
            targets = [("",str(output.get("dataset_id","")),int(plan["row_count"]))]
        for _,target,_ in targets:
            if not target:
                raise ValueError("Preview requires an explicit output Dataset ID.")
            if str(host.call("::GX::datasetField",target,"id","")):
                raise ValueError("Dataset ID '"+target+"' already exists. Choose a new output ID.")
        shown = targets[:128]
        sample_ids = [str(v["variable_id"]) for v in descriptors[:sample_column_limit]]
        sample_limit=max(1,min(20,4096//max(1,len(shown)*len(sample_ids))))
        parts=[]
        for member,target,nrows in shown:
            view = str(host.call("::GX::datasetTransformOpenView",host.session,{"plan_id":token},member))
            stream = None
            try:
                count = min(nrows,sample_limit)
                stream = str(host.call("::GX::datasetTransformOpenViewStream",view,sample_ids,max(1,count),{"start":0,"count":count}))
                chunk = host.as_dict(host.call("::GX::datasetTransformStreamNext",stream))
                columns = host.as_dict(chunk["values"])
                sample = [[display(v,120) for v in host.as_list(columns[key])] for key in sample_ids]
                if int(chunk["nrows"]) != count or any(len(c)!=count for c in sample):
                    raise ValueError("CORE preview stream returned unexpected dimensions.")
                parts.append({"dataset_id":target,"row_count":nrows,"sample_count":count,"sample_columns":sample})
            finally:
                try:
                    if stream is not None: host.call("::GX::datasetTransformStreamClose",stream)
                finally:
                    host.call("::GX::datasetTransformCloseView",view)
        return {"format":"gxtxt.analysis.preview.v1","operation":str(normalized["operation"]),
                "authority":"DATASET_TRANSFORM_API_v1 plan / logical view",
                "contract":str(plan["contract"]),"column_count":len(descriptors),
                "schema":specs,"sample_ids":sample_ids,"part_count":len(targets),"parts":parts,
                "total_rows":sum(n for _,_,n in targets),
                "recipe":json.dumps(manifest,ensure_ascii=False,indent=2),
                "note":"Computed from the complete source; displayed cells are a bounded sample. Long text may be shortened. No Dataset published."}
    finally:
        host.call("::GX::datasetTransformReleasePlan",token)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--runtime', required=True)
    parser.add_argument('--request', required=True)
    parser.add_argument('--result', required=True)
    parser.add_argument('--preview', action='store_true')
    args = parser.parse_args()
    host = Host(Path(args.runtime))
    try:
        manifest = json.loads(Path(args.request).read_text(encoding='utf-8'))
        if 'selection_id' in manifest:
            selection = manifest.pop('selection_id')
            operation = manifest.pop('selection_operation', 'keep')
            trace = manifest.pop('selection_trace', False)
            members = host.as_list(host.call('::GX::datasetSelectionMembers', host.session, selection, operation))
            sources = []
            for value in members:
                source = host.as_dict(value)
                for key in ('rows', 'variable_ids'):
                    if key in source: source[key] = host.as_list(source[key])
                for key in ('row_filters', 'selection_filters'):
                    if key in source: source[key] = [host.as_dict(v) for v in host.as_list(source[key])]
                if trace:
                    if not source.get('y_variable_id'):
                        raise ValueError('Trace extraction requires an X/Y binding for every Selection member')
                    source['variable_ids'] = list(dict.fromkeys([source['x_variable_id'], source['y_variable_id']]))
                sources.append(source)
            manifest['sources'] = sources
        result = preview(host,manifest) if args.preview else invoke(host, 'execute', [manifest])
        destination = Path(args.result)
        temporary = destination.with_name(destination.name + '.tmp')
        temporary.write_text(json.dumps(result, ensure_ascii=False, indent=2), encoding='utf-8')
        temporary.replace(destination)
        if args.preview:
            print('Dataset Transform preview completed; no publication')
        else:
            print('Dataset Transform published ' + str(result.get('dataset_id', result.get('dataset_ids'))))
    finally:
        host.cleanup()

if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
