#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Create a canonical CSV from a source table without modifying the RAW input."""
import argparse, collections, csv, hashlib, io, re, math, sys
from contextlib import contextmanager, nullcontext
from itertools import chain

def arguments(argv=None):
    p = argparse.ArgumentParser()
    p.add_argument('--input', required=True)
    p.add_argument('--output')
    p.add_argument('--probe-headerless-delimiter', action='store_true')
    p.add_argument('--prepare', action='store_true')
    p.add_argument('--prepare-inventory', action='store_true')
    p.add_argument('--delimiter', required=True)
    p.add_argument('--header-rows', type=int, required=True)
    p.add_argument('--map', action='append', default=[], help='1-based source column=canonical_name')
    p.add_argument('--encoding', default='utf-8-sig')
    p.add_argument('--skip-leading', type=int, default=0)
    p.add_argument('--footer-rows', type=int, default=0)
    p.add_argument('--comment-prefix', default='')
    p.add_argument('--whitespace', action='store_true')
    p.add_argument('--decimal', choices=('dot', 'comma'), default='dot')
    p.add_argument('--scale', action='append', default=[], help='canonical_name=factor')
    p.add_argument('--offset', action='append', default=[], help='canonical_name=value')
    args = p.parse_args(argv)
    if args.prepare_inventory and not args.prepare:
        p.error('--prepare-inventory requires --prepare')
    if not args.output and not args.probe_headerless_delimiter:
        p.error('--output is required for conversion')
    return args


def headerless_delimiter(probe, options):
    # Probe one bounded logical record. Ignore separators inside quoted fields.
    budget = 65536
    quoted = False
    separators = set()
    started = False
    field_start = True
    skip = options.skip_leading
    while budget > 0:
        line = probe.readline(budget + 1)
        if len(line) > budget:
            break
        if not line:
            raise ValueError('No complete headerless record for delimiter detection')
        budget -= len(line)
        if skip:
            skip -= 1
            continue
        if options.comment_prefix and line.lstrip().startswith(options.comment_prefix):
            continue
        if not started and not line.rstrip('\r\n'):
            continue
        started = True
        i = 0
        while i < len(line):
            char = line[i]
            i += 1
            if quoted:
                if char == '"':
                    if i < len(line) and line[i] == '"':
                        i += 1
                    else:
                        quoted = False
            elif char in ',;\t':
                separators.add(char)
                field_start = True
            else:
                quoted = field_start and char == '"'
                field_start = False
        if not quoted:
            if len(separators) > 1:
                raise ValueError('Ambiguous headerless delimiter; choose an explicit delimiter')
            return next(iter(separators), ',')
    raise ValueError('Automatic delimiter needs a complete record within 65536 characters; choose an explicit delimiter')


def resolve_delimiter(a, input_stream=None):
    delim = {'comma': ',', 'semicolon': ';', 'tab': '\t'}.get(a.delimiter, a.delimiter)
    if a.delimiter == 'auto':
        # Same historical first-physical-line count rule, now using the selected codec.
        with (open(a.input, 'r', encoding=a.encoding, errors='strict', newline='') if input_stream is None else nullcontext(input_stream)) as probe:
            position = probe.tell()
            try:
                if a.header_rows == 0:
                    return headerless_delimiter(probe, a)
                line = probe.readline(65537)
            finally:
                probe.seek(position)
        if len(line) > 65536: raise ValueError('Automatic delimiter needs a first line within 65536 characters; choose an explicit delimiter')
        delim = max([',', ';', '\t'], key=lambda c: len(line.split(c)))
    return delim


_HMS = re.compile(r'[0-9]+:[0-5][0-9]:[0-5][0-9](?:[.,][0-9]+)?')
_DECIMAL_COMMA = re.compile(r'[+-]?[0-9]+,[0-9]+(?:[eE][+-]?[0-9]+)?')


def column_kind(previous, token, delimiter):
    """Classify the complete column without changing a source token."""
    if previous == 'text' or not token or token.lower() in {'na', 'n/a', 'null'}:
        return previous
    if _HMS.fullmatch(token):
        current = 'hms'
    elif _DECIMAL_COMMA.fullmatch(token) and delimiter != ',':
        current = 'decimalcomma'
    else:
        try:
            float(token)
        except ValueError:
            return 'text'
        current = 'dot' if '.' in token else 'number'
    if not previous or current == previous:
        return current
    if 'hms' in (previous, current):
        return 'text'
    if previous == 'number':
        return current
    if current == 'number':
        return previous
    return 'text'


def classify_untransformed(rows, kinds, delimiter):
    for position, tokens in enumerate(zip(*rows)):
        previous = kinds[position]
        if previous == 'text':
            continue
        # Convert ordinary numeric blocks with the native float iterator. A
        # missing value, clock time, or decimal comma takes the exact scalar
        # classifier, which also handles mixed and partially typed columns.
        try:
            collections.deque(map(float, tokens), maxlen=0)
        except ValueError:
            for token in tokens:
                previous = column_kind(previous, token.strip(), delimiter)
                if previous == 'text':
                    break
        else:
            if previous == 'hms':
                previous = 'text'
            elif '.' in ''.join(tokens):
                previous = 'text' if previous == 'decimalcomma' else 'dot'
            elif not previous:
                previous = 'number'
        kinds[position] = previous


def csv_records(lines, delimiter, strict):
    try:
        yield from csv.reader(lines, delimiter=delimiter, strict=strict)
    except csv.Error as error:
        raise SystemExit(f'Invalid CSV record: {error}') from error


def write_untransformed(records, writer, indices, width, headerless, start, delimiter, kinds=None):
    identity = indices == tuple(range(width))
    last_index = max(indices)
    rows = []
    buffered_characters = 0
    rows_written = 0
    if kinds is None:
        kinds = [None] * len(indices)
    for row_number, row in enumerate(records, start=start):
        if not row:
            continue
        if headerless and len(row) != width:
            raise SystemExit(f'row {row_number} has {len(row)} columns; expected {width}')
        if last_index >= len(row):
            raise SystemExit(f'row {row_number} has only {len(row)} columns; need {last_index+1}')
        values = row if identity and len(row) == width else [row[i] for i in indices]
        rows.append(values)
        buffered_characters += sum(map(len, values))
        if len(rows) >= 1024 or buffered_characters >= 262144:
            classify_untransformed(rows, kinds, delimiter)
            writer.writerows(rows)
            rows_written += len(rows)
            rows.clear()
            buffered_characters = 0
    if rows:
        classify_untransformed(rows, kinds, delimiter)
        writer.writerows(rows)
        rows_written += len(rows)
    return rows_written, kinds


def canonicalize(a, *, input_stream=None, output_stream=None, max_rows=None, progress=None):
    delim = resolve_delimiter(a, input_stream)
    if len(delim) != 1 and not a.whitespace:
        raise SystemExit('delimiter must resolve to one character')
    if a.header_rows < 0:
        raise SystemExit('header-rows must be >= 0')
    if a.skip_leading < 0 or a.footer_rows < 0:
        raise SystemExit('skip-leading and footer-rows must be >= 0')

    mapping = []
    for item in a.map:
        left, sep, name = item.partition('=')
        if not sep or not left.isdigit() or int(left) < 1 or not name:
            raise SystemExit(f'invalid mapping: {item!r}')
        mapping.append((int(left)-1, name))

    def numeric_rules(values, label):
        out = {}
        for item in values:
            name, sep, value = item.partition('=')
            if not sep or not name or not re.fullmatch(r'[A-Za-z_][A-Za-z0-9_.-]*', name):
                raise SystemExit(f'invalid {label}: {item!r}')
            try:
                out[name] = float(value)
                if not math.isfinite(out[name]): raise ValueError('nonfinite numeric rule')
            except ValueError:
                raise SystemExit(f'invalid {label} value: {item!r}')
        return out

    scales = numeric_rules(a.scale, 'scale')
    offsets = numeric_rules(a.offset, 'offset')

    def records(handle):
        if not a.whitespace and not a.comment_prefix:
            yield from csv_records(handle, delim, a.header_rows == 0)
            return

        def eligible_lines():
            for line in handle:
                if a.comment_prefix and line.lstrip().startswith(a.comment_prefix):
                    continue
                if not line.strip() and (a.whitespace or a.comment_prefix):
                    continue
                yield line
        if a.whitespace:
            for line in eligible_lines():
                yield re.split(r'\s+', line.strip())
        else:
            yield from csv_records(eligible_lines(), delim, a.header_rows == 0)

    with (input_stream if input_stream is not None else open(a.input, 'r', encoding=a.encoding, errors='strict', newline='')) as fi:
        for _ in range(a.skip_leading):
            if fi.readline() == '':
                raise SystemExit('input ends inside configured leading rows')
        r = records(fi)
        header = None
        for _ in range(a.header_rows):
            try:
                header = next(r)
            except StopIteration:
                raise SystemExit('input ends inside configured header rows')
        if a.header_rows == 0:
            # Use the first nonempty CSV record only to discover the width.
            # Replay it through the same mapping, conversion and row accounting.
            first = next((row for row in r if row), None)
            if first is None:
                raise SystemExit('headerless input contains no data records')
            width = len(first)
            r = chain((first,), r)
            if not mapping:
                mapping = [(i, f'C{i+1}') for i in range(width)]
        else:
            width = len(header)
        if not mapping:
            # v0.8.2 batch mode: preserve all source columns and use the final
            # configured header row as canonical column names.  The historical
            # single-file path still passes explicit --map options and is unchanged.
            mapping = [(i, str(name).strip()) for i, name in enumerate(header or [])]
            if not mapping or any(not name for _, name in mapping):
                raise SystemExit('identity import requires a non-empty name for every source column')
        maxidx = max(i for i, _ in mapping)
        if maxidx >= width:
            raise SystemExit('mapping references a column outside the source table')
        selected = {name for _, name in mapping}
        if (set(scales) | set(offsets)) - selected:
            raise SystemExit('numeric transformation references an unmapped canonical column')
        with (nullcontext(output_stream) if output_stream is not None else open(a.output, 'w', encoding='utf-8', newline='')) as fo:
            w = csv.writer(fo, delimiter=',' if a.whitespace else delim, lineterminator='\n')
            w.writerow([name for _, name in mapping])
            if (not scales and not offsets and a.decimal == 'dot' and not a.footer_rows
                    and max_rows is None and progress is None and len(mapping) <= 64):
                rows_written, column_kinds = write_untransformed(
                    r, w, tuple(i for i, _ in mapping), width, a.header_rows == 0,
                    a.header_rows+a.skip_leading+1, delim)
                kinds = ['number' if kind in {None, 'dot'} else kind for kind in column_kinds]
                return {'rows': rows_written, 'kinds': kinds, 'delimiter': 'whitespace' if a.whitespace else delim}
            rows_written = 0
            column_kinds = [None] * len(mapping)
            buffered = collections.deque()
            for rowno, row in enumerate(r, start=a.header_rows+a.skip_leading+1):
                if not row:
                    continue
                buffered.append((rowno, row))
                if len(buffered) <= a.footer_rows:
                    continue
                rowno, row = buffered.popleft()
                if a.header_rows == 0 and len(row) != width:
                    raise SystemExit(f'row {rowno} has {len(row)} columns; expected {width}')
                if maxidx >= len(row):
                    raise SystemExit(f'row {rowno} has only {len(row)} columns; need {maxidx+1}')
                values = []
                for position, (i, name) in enumerate(mapping):
                    value = row[i]
                    if a.decimal == 'comma' and re.fullmatch(r'[-+]?[0-9]+(?:,[0-9]+)?(?:[eE][-+]?[0-9]+)?', value.strip()):
                        value = value.replace(',', '.')
                    if name in scales or name in offsets:
                        try:
                            number = float(value)
                        except ValueError:
                            raise SystemExit(f'row {rowno} column {name}: numeric transformation needs a number')
                        was_finite = math.isfinite(number)
                        number = number * scales.get(name, 1.0) + offsets.get(name, 0.0)
                        if was_finite and not math.isfinite(number): raise ValueError(f'row {rowno} column {name}: nonfinite numeric transformation')
                        value = format(number, '.17g')
                    column_kinds[position] = column_kind(column_kinds[position], value.strip(), delim)
                    values.append(value)
                w.writerow(values)
                rows_written += 1
                if progress is not None and rows_written % 1000 == 0: progress(rows_written)
                if max_rows is not None and rows_written >= max_rows: break

    kinds = ['number' if kind in {None, 'dot'} else kind for kind in column_kinds]
    return {'rows': rows_written, 'kinds': kinds, 'delimiter': 'whitespace' if a.whitespace else delim}


class DigestingInput(io.RawIOBase):
    """Record the exact bytes that the existing CSV decoder consumes."""

    def __init__(self, source):
        self.source = source
        self.digest = hashlib.sha256()

    def readable(self):
        return True

    def readinto(self, buffer):
        size = self.source.readinto(buffer)
        self.digest.update(memoryview(buffer)[:size])
        return size


class DigestingOutput(io.RawIOBase):
    """Record the exact bytes that the existing CSV encoder produces."""

    def __init__(self, destination):
        self.destination = destination
        self.digest = hashlib.sha256()

    def writable(self):
        return True

    def write(self, buffer):
        size = self.destination.write(buffer)
        self.digest.update(memoryview(buffer)[:size])
        return size


def prepare(args, report=print):
    # The reviewed batch row supplies an explicit delimiter. Conversion reads
    # to EOF, so the digest binds its result to all bytes of the input.
    if args.delimiter == 'auto':
        raise ValueError('Prepared CSV conversion requires the reviewed delimiter')
    with open(args.input, 'rb', buffering=0) as source, open(args.output, 'xb', buffering=0) as destination:
        raw = DigestingInput(source)
        encoded = DigestingOutput(destination)
        with io.TextIOWrapper(io.BufferedReader(raw, 1048576),
                              encoding=args.encoding, errors='strict', newline='') as stream, \
             io.TextIOWrapper(io.BufferedWriter(encoded, 1048576),
                              encoding='utf-8', newline='') as output:
            result = canonicalize(args, input_stream=stream, output_stream=output)
    report(f'source_sha256={raw.digest.hexdigest()}')
    report(f'canonical_sha256={encoded.digest.hexdigest()}')
    return result


def numeric_csv_plan(args, source, delimiter):
    """Recognize the same simple header, preserving complex headers for csv.reader."""
    first_data = b''
    for index in range(max(1, args.header_rows)):
        line = source.readline(1048577)
        if not line or len(line) > 1048576:
            return None
        if index == 0:
            line = line.removeprefix(b'\xef\xbb\xbf')
        if args.header_rows == 0:
            first_data = line
        data = line.removesuffix(b'\n').removesuffix(b'\r')
        if any((c < 32 and c != 9) or c > 126 or c == 34 for c in data):
            return None
        header = data.decode('ascii').split(delimiter) if data else []
        if not header or any(len(name) > csv.field_size_limit() for name in header):
            return None
    if len(header) > 64:
        return None
    if args.map:
        fields = []
        for option in args.map:
            column, sep, name = option.partition('=')
            if not sep or not column.isascii() or not column.isdigit() or len(column) > 3 or not name:
                return None
            index = int(column) - 1
            if not 0 <= index < len(header):
                return None
            fields.append((index, name))
    else:
        names = [name.strip() for name in header] if args.header_rows else [f'C{i+1}' for i in range(len(header))]
        if not all(names):
            return None
        fields = list(enumerate(names))
    indices, names = zip(*fields)
    if len(set(indices)) != len(indices):
        return None
    return (len(header), indices, names, first_data)


class CsvTail(io.RawIOBase):
    def __init__(self, prefix, source):
        self.prefix = memoryview(prefix)
        self.source = source

    def readable(self):
        return True

    def readinto(self, buffer):
        if not self.prefix:
            return self.source.readinto(buffer)
        n = min(len(buffer), len(self.prefix))
        buffer[:n] = self.prefix[:n]
        self.prefix = self.prefix[n:]
        return n


def classify_numeric_prefix(native, source, output, plan, args, delimiter, inventory):
    from ctypes import byref, c_uint8, create_string_buffer
    width, indices, names, pending = plan
    block_size = 1048576
    columns = (c_uint8 * len(indices))(*indices)
    target = create_string_buffer(4 * block_size + 4)
    header = io.StringIO(newline='')
    csv.writer(header, delimiter=delimiter, lineterminator='\n').writerow(names)
    output.write(header.getvalue().encode('utf-8'))

    result_type, read_prefix, _ = native
    inventory_argument = ()
    if inventory is not None:
        read_prefix, write_inventory, context = inventory
        inventory_argument = (context,)
    result = result_type()
    numeric = decimal = rows = records = 0
    while True:
        chunk = source.read(block_size)
        data = pending + chunk
        # Do not expose a partial physical line to the byte path. A long
        # physical line goes straight to the original streaming parser.
        boundary = data.rfind(b'\n') + 1 if chunk else len(data)
        if not boundary:
            pending = data
            break
        if not read_prefix(data, boundary, delimiter.encode('ascii'), columns, len(indices), width,
                           args.header_rows == 0, csv.field_size_limit(), target, len(target), byref(result),
                           *inventory_argument):
            raise ValueError('Native CSV received an invalid reviewed plan')
        output.write(memoryview(target).cast('B')[:result.written])
        numeric |= result.numeric
        decimal |= result.decimal
        rows += result.rows
        records += result.records
        pending = data[result.consumed:]
        if result.consumed < boundary or not chunk:
            break

    kinds = ['dot' if decimal & (1 << i) else 'number' if numeric & (1 << i) else None
             for i in range(len(indices))]
    if pending:
        # Everything before this boundary was one complete logical record per
        # physical line. Retain the bytes already read and their SHA-256 state
        # when quoting, another encoding character, or a complex value begins.
        with io.TextIOWrapper(io.BufferedReader(CsvTail(pending, source)), encoding='utf-8',
                              errors='strict', newline='') as tail:
            text_output = io.TextIOWrapper(output, encoding='utf-8', newline='')
            try:
                writer = csv.writer(text_output, delimiter=delimiter, lineterminator='\n')
                remaining, kinds = write_untransformed(
                    csv_records(tail, delimiter, args.header_rows == 0), writer, indices, width,
                    args.header_rows == 0, args.header_rows + records + 1, delimiter, kinds)
                rows += remaining
            finally:
                text_output.detach()
    result = {'rows': rows, 'kinds': ['number' if kind in {None, 'dot'} else kind for kind in kinds]}
    if inventory is not None:
        written = write_inventory(context, rows, target, len(target))
        if written:
            result['numeric_inventory'] = memoryview(target).cast('B')[:written].tobytes()
    return result


def numeric_csv_native():
    from ctypes import (CDLL, POINTER, Structure, c_char, c_char_p, c_int, c_size_t,
                        c_uint64, c_uint8, c_void_p)
    from pathlib import Path
    try:
        # The library only accepts caller-owned byte buffers. An unavailable
        # Linux accelerator leaves the existing portable codec in charge.
        library = CDLL(str(Path(__file__).with_name('libgxtxt_numeric_csv_v1.so')))
        read_prefix = library.gxtxt_numeric_csv_prefix_v1
    except (OSError, AttributeError):
        return None

    class Result(Structure):
        _fields_ = [(name, c_size_t) for name in ('consumed', 'written', 'records', 'rows')] + [
            ('numeric', c_uint64), ('decimal', c_uint64)]
    read_prefix.argtypes = [c_char_p, c_size_t, c_char, POINTER(c_uint8), c_size_t, c_size_t, c_int,
                            c_size_t, c_void_p, c_size_t, POINTER(Result)]
    read_prefix.restype = c_int
    inventory = None
    try:
        create = library.gxtxt_numeric_csv_inventory_create_v1
        destroy = library.gxtxt_numeric_csv_inventory_destroy_v1
        prefix = library.gxtxt_numeric_csv_prefix_inventory_v1
        write = library.gxtxt_numeric_csv_inventory_write_v1
    except AttributeError:
        pass
    else:
        create.argtypes = [c_size_t]
        create.restype = c_void_p
        destroy.argtypes = [c_void_p]
        destroy.restype = None
        prefix.argtypes = [*read_prefix.argtypes, c_void_p]
        prefix.restype = c_int
        write.argtypes = [c_void_p, c_size_t, c_void_p, c_size_t]
        write.restype = c_size_t
        inventory = create, destroy, prefix, write
    return Result, read_prefix, inventory


@contextmanager
def prepare_numeric_inventory(abi, width, enabled):
    if not enabled or abi is None:
        yield None
        return
    create, destroy, prefix, write = abi
    state = create(width)
    try:
        yield (prefix, write, state) if state else None
    finally:
        if state:
            destroy(state)


# Starting the byte adapter costs more than the complete portable conversion
# for a short file. This threshold chooses the implementation, not eligibility.
_NUMERIC_CSV_MIN_BYTES = 131072


def try_numeric_csv(args, report=print):
    from os import stat
    from stat import S_ISREG
    delimiter = {'comma': ',', 'semicolon': ';', 'tab': '\t'}.get(args.delimiter, args.delimiter)
    if (delimiter not in (',', ';', '\t') or args.encoding != 'utf-8-sig' or args.whitespace
            or args.decimal != 'dot' or args.scale or args.offset or args.comment_prefix
            or args.skip_leading or args.footer_rows or not 0 <= args.header_rows <= 64
            or len(args.map) > 64):
        return None
    info = stat(args.input)
    if not S_ISREG(info.st_mode) or info.st_size < _NUMERIC_CSV_MIN_BYTES:
        return None
    native = numeric_csv_native()
    if native is None:
        return None
    with open(args.input, 'rb', buffering=0) as raw:
        source = DigestingInput(raw) if args.prepare else raw
        with io.BufferedReader(source, 1048576) as buffered:
            plan = numeric_csv_plan(args, buffered, delimiter)
            if plan is None:
                return None
            with open(args.output, 'xb' if args.prepare else 'wb', buffering=0) as file:
                destination = DigestingOutput(file) if args.prepare else file
                with io.BufferedWriter(destination, 1048576) as output, \
                     prepare_numeric_inventory(native[2], len(plan[1]), args.prepare_inventory) as inventory:
                    result = classify_numeric_prefix(native, buffered, output, plan, args, delimiter, inventory)
    if args.prepare:
        report(f'source_sha256={source.digest.hexdigest()}')
        report(f'canonical_sha256={destination.digest.hexdigest()}')
    evidence = result.pop('numeric_inventory', None)
    if evidence is not None:
        # Optional evidence shares the converter's existing private workspace.
        # Its digest is returned on the managed channel alongside the CSV digest.
        try:
            with open(args.output + '.inventory', 'xb') as receipt:
                receipt.write(evidence)
        except OSError:
            pass
        else:
            report(f'numeric_inventory_sha256={hashlib.sha256(evidence).hexdigest()}')
    return result


def prepare_small_wave(request):
    # Every row produces the same digest and codec receipt as --prepare.
    # A bad row leaves no receipt, so its established inline importer can
    # issue the usual diagnostic without discarding other prepared rows.
    from base64 import b64decode
    from pathlib import Path
    from stat import S_ISREG

    packet = Path(request)
    with packet.open('r', encoding='ascii') as records:
        for record in records:
            row, input_path, delimiter, headers, *mappings = [
                b64decode(field, validate=True).decode('utf-8')
                for field in record.rstrip('\n').split('\t')
            ]
            if not re.fullmatch(r'[1-9][0-9]*', row) or delimiter not in ('comma', 'semicolon', 'tab'):
                raise ValueError('Invalid built-in CSV preparation row')
            destination = packet.with_name(f'canonical-{row}.csv')
            receipt = packet.with_name(f'receipt-{row}.txt')
            try:
                info = Path(input_path).stat()
                if not S_ISREG(info.st_mode) or info.st_size >= 1048576:
                    continue
                args = arguments(['--input', input_path, '--output', str(destination),
                                  '--delimiter', delimiter, '--header-rows', headers, '--prepare',
                                  *(argument for item in mappings for argument in ('--map', item))])
                output = []
                convert(args, output.append)
                with receipt.open('x', encoding='ascii') as stream:
                    stream.write('\n'.join(output) + '\n')
            except (OSError, ValueError, SystemExit):
                continue


def convert(args, report=print):
    result = try_numeric_csv(args, report)
    if result is None:
        result = prepare(args, report) if args.prepare else canonicalize(args)
    report(f"rows={result['rows']}")
    report('kinds=' + ';'.join(result['kinds']))


def main(argv=None):
    if argv is None:
        argv = sys.argv[1:]
    if len(argv) == 2 and argv[0] == '--prepare-small-wave':
        prepare_small_wave(argv[1])
        return
    args = arguments(argv)
    if args.probe_headerless_delimiter:
        if args.header_rows != 0 or args.delimiter != 'auto':
            raise SystemExit('Headerless delimiter detection requires zero header rows and auto delimiter')
        print({',': 'comma', ';': 'semicolon', '\t': 'tab'}[resolve_delimiter(args)])
        return
    convert(args)


if __name__ == '__main__':
    try:
        main()
    except ValueError as error:
        raise SystemExit(str(error)) from error
