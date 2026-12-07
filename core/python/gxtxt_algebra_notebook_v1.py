"""Retain exact admitted Algebra carriers for a native Workspace."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import hashlib
import json
from pathlib import Path
import sys
import zlib


# This is the existing mathematical Function carrier limit.
MAX_CARRIER = 16777280


def unpack_carrier(encoded, size, digest):
    if type(size) is not int or not 1 <= size <= MAX_CARRIER or type(encoded) is not str:
        raise ValueError("Invalid saved Algebra carrier size")
    if len(encoded) > 4 * ((MAX_CARRIER + 65536 + 2) // 3):
        raise ValueError("Saved Algebra carrier exceeds its transport limit")
    compressed = base64.b64decode(encoded, validate=True)
    stream = zlib.decompressobj()
    data = stream.decompress(compressed, size + 1)
    if (len(data) != size or not stream.eof or stream.unused_data or stream.unconsumed_tail or
            hashlib.sha256(data).hexdigest() != digest):
        raise ValueError("Saved Algebra carrier differs from its complete original bytes")
    return data


def check_entry_source(entry, source, digest, size, identities, tcl):
    """Bind the saved GUI row to the authenticated Function before presenting it."""
    if (entry['carrier_sha256'] != digest or entry['carrier_byte_count'] != size or
            entry['unit'] != source['unit_context']['fingerprint_sha256'] or
            entry['provider'] != source['provider']['provider_id']):
        raise ValueError('Saved Algebra entry differs from the original Function')
    for key in ('source_definition_sha256', 'source_metadata_sha256', 'source_view_sha256',
                'source_projection_id', 'object_schema_id'):
        if entry[key] != identities[key]:
            raise ValueError('Saved Algebra entry differs from the requested projection')
    if entry['slot'] in ('left', 'right'):
        if len(entry['datasets']) != 1 or len(entry['inputs']) != 1 or entry['operation'] or entry['version']:
            raise ValueError('Invalid saved Algebra operand')
        if not tcl.getboolean(tcl.call('::GX::_datasetRevisionPortableIdentifies',
                                       entry['inputs'][0], entry['datasets'][0], digest)):
            raise ValueError('Saved operand Function bytes differ from its canonical Dataset revision')
        return
    if entry['slot'] != 'result':
        raise ValueError('Unknown saved Algebra entry')
    origin = source['provenance']['origin']
    refs = origin['sources']
    if (origin['kind'] != 'derived' or origin['method_id'] != entry['operation'] or
            [ref['id'] for ref in refs] != entry['datasets'] or
            [ref['revision'] for ref in refs] != entry['inputs'] or
            any(ref['kind'] != 'canonical_dataset' for ref in refs)):
        raise ValueError('Saved Algebra operation or operand order differs from the Function provenance')
    for ref in refs:
        if not tcl.getboolean(tcl.call('::GX::_datasetRevisionPortableIdentifies',
                                       ref['revision'], ref['id'], ref['content_sha256'])):
            raise ValueError('Saved result provenance differs from a canonical operand revision')
    if not any(step['operation_id'] == entry['operation'] and step['operation_version'] == entry['version']
               and step['inputs'] == refs for step in source['provenance']['transformations']):
        raise ValueError('Saved Algebra operation version differs from the Function provenance')


def main():
    import tkinter
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from gxtxt_script_inspection import read_algebra_carrier
    tcl = tkinter.Tcl()
    try:
        request = json.loads(sys.stdin.buffer.read(16385))
        if set(request) != {"session", "run_id", "request_id", "carrier_sha256"}:
            raise ValueError("Unexpected Algebra retention request")
        original, data = read_algebra_carrier(**request)
        encoded = base64.b64encode(zlib.compress(data, 1)).decode("ascii")
        result = tcl.call("dict", "create", "carrier_sha256", original["carrier_sha256"],
                          "carrier_byte_count", len(data), "deflate_base64", encoded)
        response = tcl.call("dict", "create", "ok", 1, "result", result)
    except Exception as exc:
        response = tcl.call("dict", "create", "ok", 0, "error", str(exc)[:2048])
    print(tcl.call("format", "%s", response), flush=True)


if __name__ == "__main__":
    main()
