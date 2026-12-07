"""Decode an authenticated, bounded Code Viewer prefix in its declared text encoding."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import codecs
import re
import sys


def main():
    encoding, limit_arg, complete_arg = sys.argv[1:]
    limit = int(limit_arg)
    if not 1 <= limit <= 4194304 or complete_arg not in ("0", "1"):
        raise ValueError("Invalid document consultation limit")
    if not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}", encoding):
        raise ValueError("Invalid declared document encoding")
    codec = codecs.lookup(encoding)
    if not getattr(codec, "_is_text_encoding", False) or codec.incrementaldecoder is None:
        raise ValueError("The declared encoding does not support text consultation")
    encoded_limit = 4 * ((limit + 4 + 2) // 3)
    wire = sys.stdin.buffer.read(encoded_limit + 1)
    if len(wire) > encoded_limit:
        raise ValueError("Document consultation source exceeds the byte limit")
    data = base64.b64decode(wire, validate=True)
    complete = complete_arg == "1"
    if len(data) > limit + 4 or complete and len(data) > limit:
        raise ValueError("Invalid document consultation byte count")
    decoder = codec.incrementaldecoder(errors="strict")
    prefix = data[:limit]
    text = decoder.decode(prefix, final=complete)
    buffered, _ = decoder.getstate()
    if buffered and not complete:
        decoder.decode(data[limit:], final=False)
    output = base64.b64encode(text.encode("utf-8")).decode("ascii")
    print(len(prefix) - len(buffered), output)


if __name__ == "__main__":
    try:
        main()
    except (LookupError, ValueError) as error:
        sys.exit(f"Cannot read the document in its declared encoding: {error}")
