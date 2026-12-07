#!/usr/bin/env python3
"""CORE structural-transform worker; canonical input only through public APIs.

SQLite provides disk-backed row/key ordering. Neither a source reader nor a
Dataset publication implementation lives here. Private hex-row transport keeps
arbitrary UTF-8/text/newlines distinct without evaluating generated Tcl code.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from __future__ import annotations
import base64
from collections import OrderedDict
import itertools
import math
import re
from pathlib import Path
import sqlite3
import struct
import sys
from gxtxt_script_bridge_server import Host
from gxtxt_unit_program_v1 import compile_formula

OPERATIONS = {"project_variables", "subset_rows", "concat_rows", "merge_columns",
              "join_by_key", "rename_reorder", "curve_bundle", "build_family",
              "extract_family_member", "split_family", "split_intervals", "convert_units", "calibrate_variables",
              "transform_xy", "reverse_rows", "reverse_range", "reverse_sequence", "combine_selection", "sort_rows", "baseline_correct", "log_variables", "smooth_curve"}


def require(test, message):
    if not test:
        raise ValueError(message)


class Transform:
    def __init__(self, runtime, request, directory):
        self.host = Host(Path(runtime))
        self.directory = Path(directory)
        self.request = self.dictionary(Path(request).read_text(encoding="utf-8"))
        self.op = self.request["operation"]
        self.effective_op = self.op
        self.compatibility_conflicts = []
        require(self.op in OPERATIONS, f"Unknown transform operation '{self.op}'")
        self.options = self.dictionary(self.request.get("options", ""))
        self.output = self.dictionary(self.request.get("output", ""))
        self.sources = [self.dictionary(s) for s in self.sequence(self.request["sources"])]
        require(self.sources, "A transform requires at least one source")
        self.db = sqlite3.connect(self.directory / "rows.sqlite3")
        self.db.execute("PRAGMA cache_size=-4096")
        self.db.execute("PRAGMA temp_store=FILE")
        self.conversions = []
        self.calibrations = []
        self.coordinate_calibration = self.dictionary(self.request.get("_coordinate_calibration", ""))
        require(self.op == "calibrate_variables" or not self.coordinate_calibration, "Unexpected calibration envelope")
        self.unit_assumptions = []
        self.schema = []
        self.tables = []
        self.output_map = []
        self.family_coordinates = {}
        self.family_parts = {}
        self.part_handles = OrderedDict()
        self.input_access = None
        self.member_descriptors = []
        self.input_chunks = 0;self.max_input_chunk = 0;self.binary_columns = 0
        self.bundle_auxiliary_mapping = []

    def dictionary(self, value):
        return {str(k): v for k, v in self.host.as_dict(value).items()}

    def sequence(self, value):
        return self.host.as_list(value)

    def string(self, value):
        return str(value)

    def option(self, name, default=None):
        return self.options.get(name, default)

    def typed(self, value, spec):
        if spec["dtype"] == "string": return str(value)
        # Canonical numeric CSV cells may be missing Tcl empty objects. Keep
        # them null in the existing view, rather than converting them to zero.
        if value is None or str(value) == "": return None
        if spec["dtype"] == "bool": return int(str(value).lower() in ("1", "true"))
        if str(spec["dtype"]).startswith(("int", "uint")): return int(value)
        return float(value)

    def numeric_unit(self, symbol):
        return self.dictionary(self.host.call("::GX::unitRegistryDefinition", symbol))

    def converter(self, spec, target):
        source = spec.get("unit", "")
        if source == target: return lambda value: value
        override = {field: spec[field] for field in ("canonical_unit", "to_canonical", "from_canonical")} if spec.get("canonical_unit") else {}
        plan = self.dictionary(self.host.call("::GX::unitRegistryConversionPlan", source, target, override))
        require(spec["dtype"] != "string", "Unit conversion requires numeric variables")
        self.conversions.append(dict(plan, variable_id=spec["variable_id"]))
        target_definition = self.dictionary(plan["target_definition"])
        spec["unit"] = target
        spec["dtype"] = "float64"
        for field in ("canonical_unit", "to_canonical", "from_canonical"):
            spec[field] = target_definition[field]
        forward = compile_formula(self.host, plan["source_to_canonical"])
        inverse = compile_formula(self.host, plan["target_from_canonical"])
        ratio = float(plan["base_scale_ratio"])
        def convert(value):
            if value is None:
                return None
            canonical = forward(value) * ratio
            require(not math.isfinite(float(value)) or math.isfinite(canonical), "Unit conversion exceeds the finite numeric range")
            return inverse(canonical)
        return convert

    def calibrator(self, spec, settings):
        settings = self.dictionary(settings)
        factor, origin, output = (float(settings[key]) for key in ("calibration_factor", "input_origin", "output_origin"))
        require(all(math.isfinite(v) for v in (factor, origin, output)) and factor > 0, "Invalid calibration coefficients")
        require(spec["dtype"] in ("float32", "float64", "int8", "int16", "int32", "int64", "uint8", "uint16", "uint32", "uint64"), "Calibration requires a real numeric Variable")
        identity = factor == 1 and origin == output
        self.calibrations.append(dict(variable_id=spec["variable_id"], source_dtype=spec["dtype"], unit=spec.get("unit", ""),
            factor=factor, input_origin=origin, output_origin=output, identity=int(identity),
            coordinate_revision=int(self.option("expected_coordinate_revision"))))
        if identity:
            return lambda value: value
        spec["dtype"] = "float64"
        def convert(value):
            if value is None:
                return None
            if isinstance(value, int):
                require(int(float(value)) == value, "Calibration would lose input integer precision; select an exactly representable Variable")
            value = float(value)
            if not math.isfinite(value):
                return value
            result = output + factor * (value - origin)
            require(math.isfinite(result), "Calibration exceeds the finite binary64 range")
            return result
        return convert

    def matches(self, values, source, ordinal, filters, chosen):
        if "rows" in source:
            included = ordinal in chosen
            if (source.get("row_operation", "keep") == "keep") != included: return False
        start = int(source.get("start", self.option("start", 0)))
        count = int(source.get("count", self.option("count", -1)))
        if ordinal < start or (count >= 0 and ordinal >= start + count): return False
        for item in filters:
            identifier = item["filter_variable_id"]
            require(identifier in values, f"Filter variable '{identifier}' is absent")
            spec = self.variables[source["member_id"]][identifier]
            value = values[identifier]
            predicate = item["predicate"]
            numeric = spec["dtype"] != "string"
            integral = str(spec["dtype"]).startswith(("int", "uint")) or spec["dtype"] == "bool"
            def scalar(item):
                if not numeric: return str(item)
                if item is None: return math.nan
                if integral:
                    try: return int(item)
                    except ValueError: return float(item)
                return float(item)
            number = scalar(value)
            if predicate in ("is_nan_or_missing", "is_infinite"):
                require(numeric, "NaN/infinite predicates require a numeric variable")
                accepted = math.isnan(number) if predicate == "is_nan_or_missing" else math.isinf(number)
                if not accepted: return False
                continue
            if numeric and not math.isfinite(number) and predicate != "is_nonfinite": return False
            if predicate == "is_finite": accepted = numeric and math.isfinite(number)
            elif predicate == "is_nonfinite": accepted = numeric and not math.isfinite(number)
            else:
                target = item.get("value", "")
                target = scalar(target) if numeric and target != "" else str(target)
                if predicate == "exact_equal": accepted = number == target
                elif predicate == "not_equal": accepted = number != target
                elif predicate == "less_than": accepted = number < target
                elif predicate == "less_equal": accepted = number <= target
                elif predicate == "greater_than": accepted = number > target
                elif predicate == "greater_equal": accepted = number >= target
                elif predicate == "between_inclusive": accepted = scalar(item["lower"]) <= number <= scalar(item["upper"])
                elif predicate == "in_set": accepted = number in [scalar(v) for v in self.sequence(item["values"])]
                elif predicate == "contains": accepted = str(item["value"]) in str(number)
                elif predicate == "like":
                    expression = "".join(".*" if c == "%" else "." if c == "_" else re.escape(c) for c in str(item["value"]))
                    accepted = re.fullmatch(expression, str(number), flags=re.DOTALL) is not None
                else: raise ValueError(f"Unsupported safe row predicate '{predicate}'")
            if not accepted: return False
        if "selection_filters" in source:
            inside = self.matches(values, {"member_id": source["member_id"]}, ordinal,
                                  [self.dictionary(v) for v in self.sequence(source["selection_filters"])], set())
            require(source.get("selection_operation", "keep") in ("keep", "exclude"), "Invalid selection operation")
            return inside if source.get("selection_operation", "keep") == "keep" else not inside
        return True

    def load(self):
        self.variables = {}
        member_ids = set()
        for index, source in enumerate(self.sources):
            member = source.get("member_id", f"member{index+1}")
            require(member not in member_ids, f"Duplicate member ID '{member}'")
            source["member_id"] = member;member_ids.add(member)
            if not source.get("dataset_id"):
                continue
            self.input_access = self.host.call("::GX::datasetAccessOpen", self.host.session, source["dataset_id"])
            metadata = self.dictionary(self.host.call("::GX::datasetAccessMetadata", self.input_access))
            variables = [self.dictionary(v) for v in self.sequence(metadata["variables"])]
            variables = [v for v in variables if str(v.get("enabled", 1)) != "0" and int(v["rank"]) == 1]
            self.variables[member] = {v["variable_id"]: v for v in variables}
            for identifier, assumed in self.dictionary(source.get("assume_units", "")).items():
                require(identifier in self.variables[member], f"Unknown assumed-unit variable '{identifier}'")
                variable = self.variables[member][identifier]
                require(not variable.get("unit"), f"Cannot assume a unit for already declared '{identifier}'")
                require(variable["dtype"] != "string" and variable.get("value_kind", "number") == "number", "Unit assumptions require numeric variables")
                require(not any(variable.get(field) for field in ("canonical_unit", "to_canonical", "from_canonical")), "Normalize calibrated variables explicitly before a unit assumption")
                require(str(assumed).strip(), "An explicit assumed unit is required")
                self.numeric_unit(assumed)
                variable["unit"] = assumed
                self.unit_assumptions.append(dict(source_dataset_id=source["dataset_id"], member_id=member, variable_id=identifier, assumed_unit=assumed, original_unit="", source_schema_mutated=0))
            source["contract"] = metadata["contract"]
            source["sha256"] = str(self.host.call("::GX::datasetField", source["dataset_id"], "canonical_sha256", ""))
            selected = self.sequence(source.get("variable_ids", self.option("variable_ids", "")))
            if not selected: selected = list(self.variables[member])
            require(len(set(selected)) == len(selected), "Duplicate selected Variable IDs")
            require(all(v in self.variables[member] for v in selected), f"Unknown or non-table variable in '{source['dataset_id']}'")
            filters = [self.dictionary(v) for v in self.sequence(source.get("row_filters", ""))]
            if self.op == "extract_family_member":
                members = self.sequence(self.option("members", ""))
                require(members, "Select explicit family members")
                filters.append({"filter_variable_id": self.option("member_variable_id", "member_id"), "predicate": "in_set", "values": self.host.tcl_arg(members)})
            read_ids = list(dict.fromkeys(selected + [f["filter_variable_id"] for f in filters + [self.dictionary(v) for v in self.sequence(source.get("selection_filters", ""))]]))
            chosen = {int(v) for v in self.sequence(source.get("rows", ""))}
            require(all(v >= 0 for v in chosen), "Selected row indices must be nonnegative")
            count = int(metadata["row_count"])
            require(count < 0 or all(v < count for v in chosen), "Selected row is outside the source Dataset")
            require(int(source.get("start", self.option("start", 0))) >= 0 and int(source.get("count", self.option("count", -1))) >= -1, "Invalid row slice")
            require(source.get("row_operation", "keep") in ("keep", "exclude"), "Invalid row subset operation")
            aliases = self.dictionary(source.get("variable_map", self.option("rename", "")))
            labels = self.dictionary(self.option("display_labels", ""))
            conversions = self.dictionary(source.get("convert_units", self.option("target_units", "")))
            schema = []
            converters = []
            inherited_axes = {}
            if self.op == "extract_family_member":
                metadata_fields = self.dictionary(self.host.call("::GX::datasetMetadataRead", self.host.session, source["dataset_id"]))
                effective = self.dictionary(metadata_fields.get("transform.effective", ""))
                members = self.sequence(self.option("members", ""))
                if len(members) == 1:
                    for descriptor in self.sequence(effective.get("member_descriptors", "")):
                        descriptor = self.dictionary(descriptor)
                        if descriptor["member_id"] != members[0]: continue
                        for axis in ("x", "y"):
                            inherited_axes[descriptor.get(f"bundle_{axis}_variable_id", axis)] = self.dictionary(descriptor[f"{axis}_descriptor"])
            for identifier in selected:
                variable = dict(self.variables[member][identifier])
                if identifier in inherited_axes:
                    for field in ("unit", "display_label", "semantic_role", "value_kind", "value_format", "canonical_unit", "to_canonical", "from_canonical", "time_origin", "time_reference"):
                        variable[field] = inherited_axes[identifier].get(field, variable.get(field, ""))
                if self.op == "calibrate_variables" and identifier in self.coordinate_calibration:
                    converter = self.calibrator(variable, self.coordinate_calibration[identifier])
                else:
                    converter = self.converter(variable, conversions[identifier]) if identifier in conversions else lambda value: value
                converters.append(converter)
                variable["variable_id"] = aliases.get(identifier, identifier)
                if identifier in aliases: variable["name"] = variable["canonical"] = aliases[identifier]
                self.host.call("::GX::datasetPublicationV2ValidateId", "variable", variable["variable_id"])
                if identifier in labels: variable["display_label"] = labels[identifier]
                coordinate_ids = ""
                if self.op in ("project_variables", "rename_reorder", "split_intervals") or "missing_values" in self.options or "duplicate_rows" in self.options:
                    # Projection keeps only requested Variables, including their
                    # relationships when the referenced source is also selected.
                    related_ids = (item.strip() for item in str(variable.get("coordinate_variable_ids", "")).replace(",", ";").split(";"))
                    coordinate_ids = ";".join(aliases.get(related, related) for related in related_ids if related in selected)
                variable.update(rank=1, dimension_ids="row", axis_kind="explicit", shape="", maxshape="*", coordinate_variable_ids=coordinate_ids)
                schema.append(variable)
            names = [v["variable_id"] for v in schema]
            require(len(names) == len(set(names)), "Renamed variable IDs collide")
            table = f"source{index}"
            # Calibration uses complete tuple order, with no SQL numerical
            # comparisons. Store floating cells as round-trip text so SQLite
            # cannot normalize -0.0 or collapse NaN into SQL NULL.
            exact_float_text = self.op in ("calibrate_variables", "baseline_correct", "log_variables", "smooth_curve") or "row_index" in self.options or "lag_lead" in self.options or "missing_values" in self.options or "duplicate_rows" in self.options or "group_rows" in self.options or "grouped_aggregation" in self.options or "pivot_long_wide" in self.options or "pivot_wide_long" in self.options or "transpose_table" in self.options or self.op == "split_intervals"
            columns = ",".join(f"c{i} " + ("TEXT" if v["dtype"] in ("string", "uint64") or (exact_float_text and str(v["dtype"]).startswith("float")) else "REAL" if str(v["dtype"]).startswith("float") else "INTEGER") for i, v in enumerate(schema))
            self.db.execute(f"CREATE TABLE {table} (seq INTEGER PRIMARY KEY, source_row INTEGER, {columns})")
            # Use the same admitted provider handle for schema and rows. The
            # stream takes ownership only after it accepts the column selection.
            stream = self.host.call("::GX::_tableStreamOpenDataset", self.host.session, source["dataset_id"],
                                    read_ids, 65536, {"numeric_transport": "auto"}, self.input_access)
            self.input_access = None
            try:
                position = 0
                while True:
                    chunk = self.dictionary(self.host.call("::GX::tableStreamNext", stream))
                    self.input_chunks += 1;self.max_input_chunk = max(self.max_input_chunk, int(chunk["nrows"]))
                    values = {}
                    for item in self.sequence(chunk["columns"]):
                        column = self.dictionary(item);identifier = column["variable_id"]
                        if "binary_block" in column:
                            self.binary_columns += 1
                            block = self.dictionary(column["binary_block"])
                            formats = {"bool": "?", "int8": "b", "uint8": "B", "int16": "h", "uint16": "H", "int32": "i", "uint32": "I", "int64": "q", "uint64": "Q", "float16": "e", "float32": "f", "float64": "d"}
                            require(block["dtype"] in formats, "Unsupported typed canonical sort/transform column")
                            require(block["endian"] in ("little", "big"), "Unsupported canonical byte order")
                            fmt = ("<" if block["endian"] == "little" else ">") + formats[block["dtype"]]
                            raw = base64.b64decode(block["base64"], validate=True)
                            require(len(raw) == int(chunk["nrows"])*struct.calcsize(fmt), "Canonical binary chunk shape mismatch")
                            values[identifier] = [value[0] for value in struct.iter_unpack(fmt, raw)]
                        else: values[identifier] = self.sequence(column["values"])
                    batch = []
                    for row in range(int(chunk["nrows"])):
                        ordinal = int(chunk["offset"]) + row
                        data = {v: values[v][row] for v in read_ids}
                        if not self.matches(data, source, ordinal, filters, chosen): continue
                        data = [convert(self.typed(data[v], self.variables[member][v])) for v, convert in zip(selected, converters)]
                        data = [str(v) if v is not None and (spec["dtype"] == "uint64" or (exact_float_text and str(spec["dtype"]).startswith("float"))) else v for v,spec in zip(data,schema)]
                        batch.append((position, ordinal, *data));position += 1
                    if batch: self.db.executemany(f"INSERT INTO {table} VALUES ({','.join('?' for _ in range(len(schema)+2))})", batch)
                    if int(chunk["eof"]): break
                self.db.commit()
            finally:
                self.host.call("::GX::tableStreamClose", stream)
            source.update(selected_variable_ids=selected, schema=schema, table=table, row_count=position)
            self.tables.append(table)
        if any("native_geometry" in source for source in self.sources):
            self.load_geometry()

    def load_geometry(self):
        """Materialize owned XY resources with exact source-row tuple lookup.

        Auxiliary integer/string types stay exact. Unbound rows have explicit
        validity=0 and inert zero/empty placeholders, never invented readings.
        """
        templates = [s for s in self.sources if s.get("dataset_id")]
        prefix = self.option("lineage_prefix", "selection_")
        validity_id, gap_id = prefix+"auxiliary_valid", prefix+"break_before"
        base_template = templates[0] if templates else None
        for index, source in enumerate(self.sources):
            geometry = self.dictionary(source.get("native_geometry", ""))
            if not geometry:
                schema = source["schema"]
                require(not {validity_id,gap_id}.intersection(v["variable_id"] for v in schema), "Geometry validity/gap columns collide")
                self.db.execute(f"ALTER TABLE {source['table']} ADD COLUMN c{len(schema)} INTEGER DEFAULT 1")
                self.db.execute(f"ALTER TABLE {source['table']} ADD COLUMN c{len(schema)+1} INTEGER DEFAULT 0")
                schema.extend([self.field(validity_id,"bool"),self.field(gap_id,"bool")])
                source["selected_variable_ids"].extend([validity_id,gap_id])
                continue
            template = source if source.get("dataset_id") else base_template
            if template:
                # A preceding Dataset already augmented above is still a
                # template only for original scientific variables.
                schema = [dict(v) for v in template["schema"] if v["variable_id"] not in (validity_id,gap_id)]
                identifiers = [v for v in template["selected_variable_ids"] if v not in (validity_id,gap_id)]
                x_id, y_id = template["x_variable_id"], template["y_variable_id"]
            else:
                schema = [self.dictionary(geometry[axis+"_variable"]) for axis in ("x","y")]
                identifiers = [v["variable_id"] for v in schema]
                x_id,y_id = identifiers
            require(x_id in identifiers and y_id in identifiers and x_id!=y_id, "Native XY bindings must be distinct selected variables")
            xi,yi = identifiers.index(x_id),identifiers.index(y_id)
            for axis,axis_index in (("x",xi),("y",yi)):
                descriptor = self.dictionary(geometry[axis+"_variable"])
                require(descriptor.get("unit","")==schema[axis_index].get("unit",""), "Native/Dataset coordinate units differ; convert explicitly")
                require(schema[axis_index]["dtype"]=="float64", "Mixed Native materialization requires explicit float64 coordinate schema")
            require(not {validity_id,gap_id}.intersection(v["variable_id"] for v in schema), "Geometry validity/gap columns collide")
            table = f"geometry{index}"
            columns = ",".join(f"c{i} "+("TEXT" if v["dtype"] in ("string","uint64") else "REAL" if v["dtype"].startswith("float") else "INTEGER") for i,v in enumerate(schema))
            self.db.execute(f"CREATE TABLE {table} (seq INTEGER PRIMARY KEY,source_row INTEGER,{columns},c{len(schema)} INTEGER,c{len(schema)+1} INTEGER)")
            old_table = source.get("table")
            if old_table: self.db.execute(f"CREATE INDEX {old_table}_row ON {old_table}(source_row)")
            readers = []
            try:
                xy = open(source["_xy_resource_file"],"rb");readers.append(xy)
                row_reader = open(source["_row_resource_file"],"rb") if "_row_resource_file" in source else None
                gap_reader = open(source["_gap_resource_file"],"rb") if "_gap_resource_file" in source else None
                readers.extend(r for r in (row_reader,gap_reader) if r is not None)
                count = 0
                while True:
                    raw = xy.read(16*8192)
                    if not raw: break
                    require(len(raw)%16==0,"Truncated owned XY geometry")
                    n = len(raw)//16
                    row_data = row_reader.read(n*8) if row_reader else b""
                    gaps = gap_reader.read(n) if gap_reader else bytes(n)
                    require(len(gaps)==n and (not row_reader or len(row_data)==n*8),"Geometry lineage/gap shape mismatch")
                    rows = [r[0] for r in struct.iter_unpack("<Q",row_data)] if row_reader else [2**64-1]*n
                    batch = []
                    for offset,((x,y),ordinal,gap) in enumerate(zip(struct.iter_unpack("<dd",raw),rows,gaps)):
                        require(math.isfinite(x) and math.isfinite(y),"Native materialization requires finite XY")
                        if ordinal==2**64-1: ordinal=-1
                        original = self.db.execute(f"SELECT * FROM {old_table} WHERE source_row=?",(ordinal,)).fetchone() if old_table and ordinal>=0 else None
                        require(not (old_table and ordinal>=0 and original is None),"Native lineage row is absent from the captured Dataset source")
                        values = list(original[2:2+len(schema)]) if original else ["" if v["dtype"]=="string" else 0 for v in schema]
                        values[xi],values[yi] = x,y
                        batch.append((count+offset,ordinal,*values,int(original is not None),int(bool(gap))))
                    self.db.executemany(f"INSERT INTO {table} VALUES ({','.join('?' for _ in range(len(schema)+4))})",batch)
                    count += n
                    self.input_chunks += 1;self.max_input_chunk=max(self.max_input_chunk,n)
                require(count>0,"Owned Native geometry contains no rows")
            finally:
                for reader in readers: reader.close()
            schema.extend([self.field(validity_id,"bool"),self.field(gap_id,"bool")])
            identifiers.extend([validity_id,gap_id])
            source.update(schema=schema,selected_variable_ids=identifiers,table=table,row_count=count,x_variable_id=x_id,y_variable_id=y_id)
            source.setdefault("dataset_id","");source.setdefault("sha256","");source.setdefault("contract","table.generic")
        self.db.commit()
        self.options["native_auxiliary_policy"] = "auxiliary_valid=0 means all non-XY source variables are absent; zero/empty placeholders are not scientific values"

    def compatible(self, a, b):
        fields = ("variable_id", "dtype", "unit", "semantic_role", "value_kind", "coordinate_role", "rank")
        require(len(a) == len(b), "Concat sources have different ordered variables")
        for left, right in zip(a, b):
            for field in fields:
                require(str(left.get(field, "")) == str(right.get(field, "")), f"Concat incompatibility: {left['variable_id']} {field}")

    def source_rows(self, source):
        reverse = str(source.get("reverse", "0")).lower()
        require(reverse in ("0", "1", "false", "true", "no", "yes"), "Source reverse must be a boolean")
        reverse = reverse in ("1", "true", "yes")
        scope = self.sequence(self.option("source_member_ids", ""))
        if self.option("member_id") is not None: scope = [self.option("member_id")]
        require(not scope or set(scope).issubset({s["member_id"] for s in self.sources}), "Unknown source member scope")
        applies = not scope or source["member_id"] in scope
        if self.op == "reverse_sequence":
            require(not self.option("members", ""), "reverse_sequence uses complete source rows; member-partition steps are not supported")
            steps = [self.sequence(step) for step in self.sequence(self.option("steps", ""))]
            require(steps and len(steps) <= 65536, "reverse_sequence requires 1..65536 explicit ordered start/count steps")
            normalized = []
            for step in steps:
                require(len(step) == 2, "A reverse step is {start count}")
                require(all(re.fullmatch(r"[0-9]+", str(value)) for value in step), "Reverse step bounds must be nonnegative integers")
                start, count = map(int, step)
                require(count >= 1 and start + count <= source["row_count"], "Reverse step is outside complete source rows")
                normalized.append((start, count))
            # Reuse ordinary source ordering/reversal before the explicit steps.
            # Only a disk-indexed permutation is built, never a full row list.
            original_operation = self.op
            try:
                self.op = "concat_rows"
                base = self.source_rows(source)
            finally:
                self.op = original_operation
            if not applies: return base
            permutation = source["table"] + "_reverse_sequence"
            self.db.execute(f"CREATE TEMP TABLE {permutation}(seq INTEGER PRIMARY KEY,pos INTEGER NOT NULL)")
            self.db.executemany(f"INSERT INTO {permutation} VALUES (?,?)", ((row[0], position) for position, row in enumerate(base)))
            for start, count in normalized:
                self.db.execute(f"UPDATE {permutation} SET pos=?-pos WHERE pos>=? AND pos<?", (2*start+count-1, start, start+count))
            self.db.commit()
            return self.db.execute(f"SELECT t.* FROM {source['table']} t JOIN {permutation} p ON p.seq=t.seq ORDER BY p.pos")
        if reverse or source.get("order_variable_ids", ""):
            require(self.op != "reverse_range", "Ordered/reversed source preprocessing cannot be combined with reverse_range")
            require(not self.option("members", ""), "Source ordering/reversal cannot be combined with member-scoped reverse; use separate explicit transformations")
        if self.op == "sort_rows" or source.get("order_variable_ids", ""):
            require(self.op != "reverse_range", "Ordered source preprocessing cannot be combined with reverse_range")
            identifiers = source["selected_variable_ids"]
            keys = self.sequence(source.get("order_variable_ids", self.option("order_variable_ids", "")))
            require(keys and len(set(keys)) == len(keys), "Sort requires distinct explicit order Variable IDs")
            require(all(key in identifiers for key in keys), "Sort key must be included in the selected complete tuple")
            descending = str(self.option("descending", "0")).lower()
            require(descending in ("0", "1", "false", "true", "no", "yes"), "Sort descending must be a boolean")
            direction = "DESC" if descending in ("1", "true", "yes") else "ASC"
            if self.op == "reverse_rows" and applies: reverse = not reverse
            if reverse: direction = "ASC" if direction == "DESC" else "DESC"
            ordering = []
            for key in keys:
                index = identifiers.index(key);column = f"c{index}";dtype = source["schema"][index]["dtype"]
                if dtype != "string":
                    predicate = f"{column} IS NULL"
                    if str(dtype).startswith("float"): predicate += f" OR ABS({column})>1.7976931348623157e308"
                    require(self.db.execute(f"SELECT 1 FROM {source['table']} WHERE {predicate} LIMIT 1").fetchone() is None, "Sort keys must be finite/non-null")
                if dtype == "uint64": ordering.append(f"LENGTH({column}) {direction}")
                ordering.append(f"{column} {direction}")
            ordering.append("seq DESC" if reverse else "seq ASC")
            return self.db.execute(f"SELECT * FROM {source['table']} ORDER BY {','.join(ordering)}")
        if self.op in ("reverse_rows", "reverse_range") and self.option("members", ""):
            identifiers = source["selected_variable_ids"]
            variable = self.option("member_variable_id", "member_id")
            require(variable in identifiers, "Member-scoped reverse requires a selected member identity variable")
            column = f"c{identifiers.index(variable)}"
            members = [str(v) for v in self.sequence(self.option("members"))]
            marks = ",".join("?" for _ in members)
            counts = dict(self.db.execute(f"SELECT {column},COUNT(*) FROM {source['table']} WHERE {column} IN ({marks}) GROUP BY {column}", members))
            require(set(counts) == set(members), "Requested reverse member is absent")
            ordering = "p.n+1-p.rn"
            if self.op == "reverse_range":
                ranges = [self.sequence(r) for r in self.sequence(self.option("ranges", ""))]
                require(ranges, "Member reverse_range requires start/count ranges")
                occupied = [];parts = []
                for item in ranges:
                    require(len(item) == 2, "A reverse range is {start count}")
                    start,count = map(int,item)
                    require(start >= 0 and count >= 1 and all(start+count<=n for n in counts.values()), "Reverse range is outside a selected member")
                    require(all(start+count<=a or start>=b for a,b in occupied), "Reverse ranges overlap")
                    occupied.append((start,start+count))
                    parts.append(f"WHEN p.rn>{start} AND p.rn<={start+count} THEN {2*start+count+1}-p.rn")
                ordering = f"CASE {' '.join(parts)} ELSE p.rn END"
            query = f"""WITH positioned AS (
                SELECT seq,{column} member,ROW_NUMBER() OVER(PARTITION BY {column} ORDER BY seq) rn,COUNT(*) OVER(PARTITION BY {column}) n FROM {source['table']}),
                permutation AS (SELECT p.seq target_seq,q.seq source_seq FROM positioned p JOIN positioned q ON p.member=q.member AND q.rn={ordering} WHERE p.member IN ({marks}))
                SELECT t.* FROM {source['table']} t LEFT JOIN permutation p ON t.seq=p.source_seq ORDER BY COALESCE(p.target_seq,t.seq)"""
            return self.db.execute(query,members)
        query = f"SELECT * FROM {source['table']} ORDER BY seq"
        if (self.op == "reverse_rows" and applies) != reverse:
            query += " DESC"
        elif self.op == "reverse_range" and applies:
            ranges = [self.sequence(r) for r in self.sequence(self.option("ranges", ""))]
            require(ranges, "reverse_range requires explicit start/count ranges")
            occupied = []
            parts = []
            for item in ranges:
                require(len(item) == 2, "A reverse range is {start count}")
                start, count = map(int, item)
                require(start >= 0 and count >= 1 and start + count <= source["row_count"], "Reverse range is outside member rows")
                require(all(start + count <= a or start >= b for a, b in occupied), "Reverse ranges overlap")
                occupied.append((start, start + count))
                parts.append(f"WHEN seq >= {start} AND seq < {start+count} THEN {2*start+count-1}-seq")
            query = f"SELECT * FROM {source['table']} ORDER BY CASE {' '.join(parts)} ELSE seq END"
        return self.db.execute(query)

    @staticmethod
    def field(identifier, dtype="string", unit="", role="auxiliary"):
        return {"variable_id": identifier, "name": identifier, "display_label": identifier.replace("_", " "),
                "dtype": dtype, "unit": unit, "semantic_role": role, "coordinate_role": "coordinate" if role == "coordinate" else "auxiliary" if role == "auxiliary" else "data",
                "value_kind": "text" if dtype == "string" else "number", "rank": 1, "dimension_ids": "row", "axis_kind": "explicit"}

    def bundle(self):
        representation = self.option("representation", "long")
        require(representation in ("wide", "long", "family"), "Curve bundle representation must be wide or long/family")
        positions = []
        for source in self.sources:
            ids = source["selected_variable_ids"]
            require(source.get("x_variable_id") in ids and source.get("y_variable_id") in ids, "Curve sources require explicit X/Y Variable IDs")
            positions.append((ids.index(source["x_variable_id"]), ids.index(source["y_variable_id"])))
        preserve=str(self.option("preserve_auxiliary","0")).lower() in ("1","true","yes") or any("native_geometry" in source for source in self.sources)
        auxiliary=[]
        if preserve:
            for source,(x,y) in zip(self.sources,positions):
                for i,specification in enumerate(source["schema"]):
                    if i in (x,y): continue
                    specification=dict(specification);old=specification["variable_id"]
                    specification["variable_id"]=source["member_id"]+"_"+old
                    specification["name"]=specification["canonical"]=specification["variable_id"]
                    self.host.call("::GX::datasetPublicationV2ValidateId","variable",specification["variable_id"])
                    auxiliary.append((source,i,specification))
                    self.bundle_auxiliary_mapping.append({"source_dataset_id":source["dataset_id"],"source_variable_id":source["selected_variable_ids"][i],"member_id":source["member_id"],"output_variable_id":specification["variable_id"]})
        if representation == "wide":
            first = self.sources[0];x, _ = positions[0]
            x_spec = dict(first["schema"][x]);x_spec["variable_id"] = "x"
            self.schema = [x_spec]
            for source, (x, y) in zip(self.sources, positions):
                require(source["row_count"] == first["row_count"], "Wide curves have different point counts")
                require(source["schema"][x].get("unit", "") == x_spec.get("unit", ""), "Wide X units differ; request explicit conversion")
                spec = dict(source["schema"][y]);spec["variable_id"] = f"y_{source['member_id']}"
                self.host.call("::GX::datasetPublicationV2ValidateId", "variable", spec["variable_id"])
                self.schema.append(spec)
            if preserve:
                self.schema.extend(dict(spec) for _,_,spec in auxiliary)
                self.schema.extend(self.field("source_row_"+source["member_id"],"int64") for source in self.sources)
            cursors = [self.bundle_rows(source) for source in self.sources]
            tolerance = float(self.option("x_tolerance", 0))
            require(math.isfinite(tolerance) and tolerance >= 0, "Invalid explicit X tolerance")
            for rows in zip(*cursors):
                xs = [row[2+x] for row, (x, _) in zip(rows, positions)]
                require(all(x is not None and math.isfinite(x) and abs(x-xs[0]) <= tolerance for x in xs), "Wide X coordinates do not match; interpolation is not performed")
                values={source["member_id"]:row for source,row in zip(self.sources,rows)}
                extra=([values[source["member_id"]][2+i] for source,i,_ in auxiliary]+[row[1] for row in rows]) if preserve else []
                yield [xs[0]] + [row[2+y] for row, (_, y) in zip(rows, positions)] + extra
            return
        lineage = [self.field("member_id"), self.field("source_dataset_id"), self.field("source_sha256"),
                   self.field("source_row_ordinal", "int64"), self.field("source_x_variable_id"),
                   self.field("source_y_variable_id"), self.field("x_unit"), self.field("y_unit")]
        axes = []
        for axis, position in (("x",0),("y",1)):
            specs = [source["schema"][xy[position]] for source,xy in zip(self.sources,positions)]
            units = {spec.get("unit", "") for spec in specs}
            spec = dict(specs[0]);spec.update(variable_id=axis, name=axis, canonical=axis, dtype="float64", coordinate_role="coordinate" if axis=="x" else "data")
            if len(units)>1:
                spec.update(unit="", canonical_unit="", to_canonical="", from_canonical="", value_kind="number", value_format="")
            if len({v.get("display_label", "") for v in specs})>1: spec["display_label"] = axis.upper()
            axes.append(spec)
        self.schema = axes + lineage
        family_axes = self.sequence(self.option("family_axes", "")) if self.op == "build_family" else []
        if self.op == "build_family":
            require(len(family_axes) in (1, 2) and len(set(family_axes)) == len(family_axes), "Family requires one or two distinct coordinate axes")
            keys = set();coordinates = {axis: set() for axis in family_axes}
            for source in self.sources:
                params = self.dictionary(source.get("family_coordinates", ""))
                require(set(params) == set(family_axes), "Missing or unknown family coordinates")
                key = tuple(float(params[axis]) for axis in family_axes)
                require(all(math.isfinite(v) for v in key), "Family coordinates must be finite")
                require(key not in keys, "Duplicate family coordinate combination")
                keys.add(key)
                for axis, value in zip(family_axes, key): coordinates[axis].add(value)
            require(len(family_axes) == 1 or len(keys) == math.prod(len(v) for v in coordinates.values()), "Incomplete rectangular two-dimensional family")
            self.family_coordinates = {axis: sorted(values) for axis, values in coordinates.items()}
            units = self.dictionary(self.option("family_units", ""))
            for axis in family_axes:
                self.host.call("::GX::datasetPublicationV2ValidateId", "variable", axis)
                require(axis not in [v["variable_id"] for v in self.schema], "Family axis conflicts with a lineage variable")
                self.schema.append(self.field(axis, "float64", units.get(axis, "1"), "coordinate"))
        if preserve:
            self.schema.extend(dict(spec) for _,_,spec in auxiliary)
            self.schema.extend(self.field("member_present_"+source["member_id"],"bool") for source in self.sources)
            self.options["family_auxiliary_policy"]="Per-member original dtypes/descriptors; member_present=0 means its zero/empty placeholders are absent. Native auxiliary_valid additionally marks unbound source values."
        for source, (x, y) in zip(self.sources, positions):
            units = [source["schema"][x].get("unit", ""), source["schema"][y].get("unit", "")]
            params = self.dictionary(source.get("family_coordinates", ""))
            for row in self.bundle_rows(source):
                extra=([row[2+i] if owner is source else "" if spec["dtype"]=="string" else 0 for owner,i,spec in auxiliary]+[int(owner is source) for owner in self.sources]) if preserve else []
                yield [row[2+x], row[2+y], source["member_id"], source["dataset_id"], source["sha256"], row[1], source["x_variable_id"], source["y_variable_id"], *units] + [float(params[axis]) for axis in family_axes] + extra

    def bundle_rows(self, source):
        """A gap belongs to an edge; reversing a member moves it to that edge's new end."""
        gap = next((i for i, v in enumerate(source["schema"])
                    if v["variable_id"] == self.option("lineage_prefix", "selection_")+"break_before"), None)
        reverse = str(source.get("reverse", "0")).lower() in ("1", "true", "yes")
        first = True
        for record in self.source_rows(source):
            if gap is not None:
                record = list(record)
                if first:
                    record[2+gap] = 0
                elif reverse:
                    following = self.db.execute(f"SELECT c{gap} FROM {source['table']} WHERE seq=?", (record[0]+1,)).fetchone()
                    record[2+gap] = int(bool(following and following[0]))
            first = False
            yield record

    def merged(self):
        require(len(self.sources) >= 2, "Merge requires at least two sources")
        self.schema = [dict(v) for source in self.sources for v in source["schema"]]
        names = [v["variable_id"] for v in self.schema]
        require(len(set(names)) == len(names), "Merge Variable IDs collide; supply explicit variable_map per source")
        mode = self.option("mode", "row_index")
        if mode == "row_index":
            require(len({s["row_count"] for s in self.sources}) == 1, "Row-index merge requires identical row counts")
            for rows in zip(*(self.source_rows(s) for s in self.sources)):
                yield list(itertools.chain.from_iterable(row[2:] for row in rows))
            return
        require(mode == "exact_key" or self.op == "join_by_key", "Unsupported merge mode")
        require(len(self.sources) == 2, "Exact key join requires two sources")
        keys = [self.sequence(k) for k in self.sequence(self.option("keys", ""))]
        require(keys and all(len(k) == 2 for k in keys), "Join keys must be explicit left/right Variable ID pairs")
        a, b = self.sources
        indices = [(a["selected_variable_ids"].index(left), b["selected_variable_ids"].index(right)) for left, right in keys]
        for left, right in indices:
            av, bv = a["schema"][left], b["schema"][right]
            require(av["dtype"] == bv["dtype"] and av.get("unit", "") == bv.get("unit", ""), "Exact keys have incompatible dtype/units")
        policy = self.option("duplicate_policy", "error")
        require(policy in ("error", "all"), "Duplicate policy must be error or explicit all")
        require(self.op != "merge_columns" or policy == "error", "Exact-key merge requires unique keys")
        for source, side in ((a, 0), (b, 1)):
            fields = [f"c{pair[side]}" for pair in indices]
            if policy == "error":
                duplicate = self.db.execute(f"SELECT 1 FROM {source['table']} GROUP BY {','.join(fields)} HAVING COUNT(*)>1 LIMIT 1").fetchone()
                require(duplicate is None, f"Duplicate join key in Dataset '{source['dataset_id']}'")
            require(self.db.execute(f"SELECT 1 FROM {source['table']} WHERE {' OR '.join(f'{f} IS NULL' for f in fields)} LIMIT 1").fetchone() is None, "Null/nonfinite join keys are not valid exact keys")
            self.db.execute(f"CREATE INDEX keys_{source['table']} ON {source['table']} ({','.join(fields)})")
        join = self.option("join", "inner")
        require(join in ("inner", "left"), "Join must be inner or left")
        condition = " AND ".join(f"a.c{left}=b.c{right}" for left, right in indices)
        if self.op == "merge_columns":
            matches = self.db.execute(f"SELECT COUNT(*) FROM {a['table']} a JOIN {b['table']} b ON {condition}").fetchone()[0]
            require(matches == a["row_count"] == b["row_count"], "Exact-key merge requires complete equal key sets")
        columns = [f"a.c{i}" for i in range(len(a["schema"]))] + [f"b.c{i}" for i in range(len(b["schema"]))]
        query = f"SELECT {','.join(columns)} FROM {a['table']} a {'LEFT JOIN' if join=='left' else 'JOIN'} {b['table']} b ON {condition} ORDER BY a.seq,b.seq"
        if join == "left":
            for spec in self.schema[len(a["schema"]):]:
                if spec["dtype"] != "string": spec["dtype"] = "float64"
        for row in self.db.execute(query):
            if join == "left":
                for value, spec in zip(row[len(a["schema"]):], b["schema"]):
                    if value is not None and str(spec["dtype"]).startswith(("int", "uint")):
                        require(abs(int(value)) <= 2**53, "Left-join NaN representation would lose integer precision")
            yield list(row)

    def lag_lead(self):
        # The canonical source is disk-indexed by original row position in load().
        # SQL joins use exact integer row addresses, never coordinate arithmetic.
        require(self.op == "project_variables" and len(self.sources) == 1, "lag_lead requires one complete source")
        source = self.sources[0]
        schema = [dict(v) for v in source["schema"]]
        ids = [v["variable_id"] for v in schema]
        opt = self.dictionary(self.option("lag_lead"))
        source_id = opt["source_variable_id"]
        require(source_id in ids, "Unknown Lag/Lead source Variable ID")
        column = ids.index(source_id)
        original = schema[column]
        dtype = str(original["dtype"])
        require(dtype in ("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string"), "Unsupported Lag/Lead value dtype")
        offset = int(opt["offset"])
        require(0 < abs(offset) <= 2147483647, "Invalid Lag/Lead offset")
        require(opt["boundary_policy"] == "masked", "Lag/Lead boundary policy must be masked")
        shifted_id, valid_id, ordinal_id = (opt[k] for k in ("output_variable_id","valid_variable_id","source_row_variable_id"))
        generated = [shifted_id, valid_id, ordinal_id]
        require(len(set(generated)) == 3 and not set(generated).intersection(ids), "Lag/Lead output Variable IDs collide")
        for identifier in generated: self.host.call("::GX::datasetPublicationV2ValidateId", "variable", identifier)
        value = self.field(shifted_id, dtype, original.get("unit",""), "auxiliary")
        # Carry the physical representation, not a coordinate binding or a
        # new instrument measurement identity.
        for key in ("value_kind","value_format","decimal_separator","canonical_unit","to_canonical","from_canonical","time_origin","time_reference"):
            if key in original: value[key] = original[key]
        valid = self.field(valid_id, "bool")
        valid["display_label"] = "Shifted source row exists"
        ordinal = self.field(ordinal_id, "int64", "1")
        ordinal["display_label"] = "Shifted source row ordinal (-1 absent)"
        self.schema = schema + [value, valid, ordinal]
        table = source["table"]
        require(not self.db.execute(f"SELECT 1 FROM {table} WHERE seq!=source_row LIMIT 1").fetchone(), "Lag/Lead requires complete original source order")
        if opt["scope"] == "global":
            require(not opt["group_variable_id"], "Global Lag/Lead requires no group")
            query = f"SELECT a.*,b.source_row,b.c{column} FROM {table} a LEFT JOIN {table} b ON b.seq=a.seq-? ORDER BY a.seq"
        elif opt["scope"] == "by_group":
            key = opt["group_variable_id"]
            require(key in ids, "Unknown Lag/Lead group Variable ID")
            group_col = ids.index(key)
            group_dtype = str(schema[group_col]["dtype"])
            require(group_dtype == "string" or group_dtype == "bool" or group_dtype.startswith(("int","uint")), "Lag/Lead groups require exact string, boolean or integer keys")
            require(not self.db.execute(f"SELECT 1 FROM {table} WHERE c{group_col} IS NULL OR c{group_col}='' LIMIT 1").fetchone(), "Lag/Lead group contains missing or empty keys")
            # SQLite window order defines each group's subsequence even when
            # members are interleaved; index is on the disk-backed temp table.
            affinity = "TEXT" if group_dtype in ("string","uint64") else "INTEGER"
            self.db.execute(f"CREATE TABLE lag_positions (seq INTEGER PRIMARY KEY, group_key {affinity} NOT NULL, pos INTEGER NOT NULL)")
            self.db.execute(f"INSERT INTO lag_positions SELECT seq,c{group_col},ROW_NUMBER() OVER (PARTITION BY c{group_col} ORDER BY seq)-1 FROM {table}")
            self.db.execute("CREATE UNIQUE INDEX lag_group_pos ON lag_positions(group_key,pos)")
            query = f"SELECT a.*,b.source_row,b.c{column} FROM {table} a JOIN lag_positions pa ON pa.seq=a.seq LEFT JOIN lag_positions pb ON pb.group_key=pa.group_key AND pb.pos=pa.pos-? LEFT JOIN {table} b ON b.seq=pb.seq ORDER BY a.seq"
        else:
            raise ValueError("Invalid Lag/Lead scope")
        placeholder = "NaN" if dtype.startswith("float") else "" if dtype == "string" else 0
        self.options["lag_lead_order_policy"] = "original canonical row order, within exact key subsequence if grouped; no sorting or wrap"
        self.options["lag_lead_mask_policy"] = "false means no shifted row; float NaN, string empty, integer/boolean zero placeholders invalid; true only certifies a row exists, not finite/nonmissing value"
        self.options["lag_lead_source_ordinal_policy"] = "zero-based immediate source row ordinal; -1 when absent"
        matched = 0
        for record in self.db.execute(query,(offset,)):
            source_ordinal, shifted = record[-2:]
            exists = source_ordinal is not None
            matched += int(exists)
            yield list(record[2:-2]) + [shifted if exists else placeholder, int(exists), source_ordinal if exists else -1]
        self.options["lag_lead_matched_rows"] = matched

    def missing_values(self):
        # The existing row predicate authority classifies canonical values.
        # Complete original tuples remain disk-backed, in original order.
        source = self.sources[0]
        schema = [dict(v) for v in source["schema"]]
        ids = [v["variable_id"] for v in schema]
        opt = self.dictionary(self.option("missing_values"))
        action, policy = opt["action"], opt["policy"]
        source_id = opt["source_variable_id"]
        require(source_id in ids, "Unknown Missing Values source Variable ID")
        column = ids.index(source_id)
        original = schema[column]
        dtype = str(original["dtype"])
        require(dtype in ("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string"), "Unsupported Missing Values dtype")
        if policy in ("nonfinite","nan_or_missing","infinite"):
            require(dtype in ("float32","float64"), "Missing Values numerical policy requires float32 or float64")
            pred = {"nonfinite":"is_nonfinite","nan_or_missing":"is_nan_or_missing","infinite":"is_infinite"}[policy]
            predicate = {"filter_variable_id":source_id,"predicate":pred}
        elif policy == "empty_text":
            require(dtype == "string", "empty_text requires a string Variable")
            predicate = {"filter_variable_id":source_id,"predicate":"exact_equal","value":""}
        elif policy == "mask_false":
            mask_id = opt["mask_variable_id"]
            require(mask_id in ids and schema[ids.index(mask_id)]["dtype"] == "bool", "mask_false requires a declared bool Variable")
            predicate = {"filter_variable_id":mask_id,"predicate":"exact_equal","value":"0"}
        else:
            raise ValueError("Invalid Missing Values policy")
        outputs = [opt["source_row_variable_id"]]
        if action in ("flag","fill_constant"): outputs.insert(0,opt["flag_variable_id"])
        if action == "fill_constant": outputs.insert(0,opt["output_variable_id"])
        require(len(set(outputs)) == len(outputs) and not set(outputs).intersection(ids), "Missing Values output Variable IDs collide")
        for identifier in outputs: self.host.call("::GX::datasetPublicationV2ValidateId", "variable", identifier)
        replacement = None
        self.schema = schema
        if action == "fill_constant":
            raw = str(opt["replacement"])
            require(raw != "", "Missing Values requires explicit replacement")
            if dtype.startswith("float"):
                require(re.fullmatch(r"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?", raw), "Replacement must be a finite decimal in source units")
                replacement = float(raw)
                require(math.isfinite(replacement), "Replacement must be finite")
                if dtype == "float32":
                    try:
                        rounded = struct.unpack("f",struct.pack("f",replacement))[0]
                    except OverflowError:
                        raise ValueError("Replacement exceeds float32 range")
                    require(math.isfinite(rounded) and (replacement == 0 or rounded != 0), "Replacement exceeds float32 range")
                    replacement = rounded
            elif dtype.startswith(("int","uint")):
                require(re.fullmatch(r"[+-]?[0-9]+",raw), "Replacement must be an exact decimal integer")
                replacement = int(raw)
                width = int(dtype[4:] if dtype.startswith("uint") else dtype[3:])
                low,high = (0,2**width-1) if dtype.startswith("uint") else (-2**(width-1),2**(width-1)-1)
                require(low <= replacement <= high, "Replacement outside integer dtype range")
            elif dtype == "bool":
                require(raw in ("0","1"), "Boolean replacement must be explicitly 0 or 1")
                replacement = int(raw)
            else:
                replacement = raw
            new = self.field(opt["output_variable_id"], dtype, original.get("unit",""), "auxiliary")
            for key in ("value_kind","value_format","decimal_separator","canonical_unit","to_canonical","from_canonical","time_origin","time_reference"):
                if key in original: new[key] = original[key]
            new["semantic_reason"] = "Explicit constant substitution; consult missing flag and source row ordinal"
            self.schema = self.schema + [new]
            self.options["missing_replacement_effective"] = str(replacement)
        if action in ("flag","fill_constant"):
            flag = self.field(opt["flag_variable_id"],"bool")
            flag["display_label"] = "Matches explicit missing-value policy"
            self.schema = self.schema + [flag]
        ordinal = self.field(opt["source_row_variable_id"],"uint64","1")
        ordinal["display_label"] = "Original source row ordinal (zero based)"
        self.schema = self.schema + [ordinal]
        matched = kept = replaced = 0
        for record in self.source_rows(source):
            require(record[0] == record[1], "Missing Values requires complete original source order")
            row = list(record[2:])
            values = dict(zip(ids,row))
            if policy == "mask_false":
                require(values[mask_id] in (0,1), "Missing Values mask must contain complete bool values")
            missing = self.matches(values,{"member_id":source["member_id"]},record[1],[predicate],set())
            matched += int(missing)
            if (action == "drop_missing" and missing) or (action == "keep_missing" and not missing):
                continue
            kept += 1
            if action == "fill_constant":
                row += [replacement if missing else row[column]]
                replaced += int(missing)
            if action in ("flag","fill_constant"): row += [int(missing)]
            yield row + [record[1]]
        self.options["missing_matched_rows"] = matched
        self.options["missing_kept_rows"] = kept
        self.options["missing_replaced_rows"] = replaced
        self.options["missing_policy_note"] = "Explicit selected predicate only; numerical blank/NaN share canonical missing semantics; mask_false does not test the value; no implicit replacement or row reorder"

    @staticmethod
    def typed_tuple_key(values, dtypes, missing_policy, ordinal, operation="Duplicate Rows"):
        """Unambiguous exact key in a fixed ordered schema; no digest or float conversion for integers."""
        parts = []
        missing = False
        for raw, dtype in zip(values,dtypes):
            absent = raw is None or (dtype == "string" and raw == "")
            if not absent and dtype.startswith("float"):
                number = float(raw)
                absent = math.isnan(number)
            if absent:
                missing = True
                parts.append(b"M")
                continue
            if dtype.startswith("float"):
                # Numeric equality: signed zeros equal; +/- infinity distinct.
                payload = struct.pack(">d", 0.0 if number == 0 else number)
            elif dtype.startswith(("int","uint")) or dtype == "bool":
                payload = str(int(raw)).encode("ascii")
            else:
                payload = str(raw).encode("utf-8")
            parts.append(b"V" + struct.pack(">Q", len(payload)) + payload)
        if missing:
            require(missing_policy != "reject", f"Missing {operation} key at source row {ordinal}")
            if missing_policy == "distinct":
                return b"D" + struct.pack(">Q",ordinal)
        return b"K" + b"".join(parts)

    def duplicate_rows(self):
        require(self.op == "subset_rows" and len(self.sources)==1, "Duplicate Rows requires one complete source")
        source = self.sources[0]
        schema = [dict(v) for v in source["schema"]]
        ids = [v["variable_id"] for v in schema]
        opt = self.dictionary(self.option("duplicate_rows"))
        mode = opt["key_mode"]
        keys = list(self.sequence(opt["key_variable_ids"])) if mode == "selected_keys" else ids[:]
        require(keys and len(set(keys))==len(keys) and all(k in ids for k in keys), "Unknown or duplicate Duplicate Rows key Variable IDs")
        indices = [ids.index(k) for k in keys]
        dtypes = [str(schema[i]["dtype"]) for i in indices]
        require(all(t in ("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string") for t in dtypes), "Unsupported Duplicate Rows key dtype")
        retention, missing_policy = opt["retention"], opt["missing_policy"]
        count_id, ordinal_id = opt["count_variable_id"],opt["source_row_variable_id"]
        require(count_id != ordinal_id and not {count_id,ordinal_id}.intersection(ids), "Duplicate Rows output Variable IDs collide")
        for identifier in (count_id,ordinal_id):
            self.host.call("::GX::datasetPublicationV2ValidateId", "variable", identifier)
        count = self.field(count_id,"uint64","1")
        count["display_label"] = "Source rows sharing this key (including retained row)"
        ordinal = self.field(ordinal_id,"uint64","1")
        ordinal["display_label"] = "Retained original source row ordinal (zero based)"
        self.schema = schema + [count,ordinal]
        # One disk-backed BLOB key per equivalence class; SQLite never casts
        # uint64 to REAL or uses delimiter concatenation for composite keys.
        self.db.execute("CREATE TABLE duplicate_keys (key BLOB PRIMARY KEY, first_seq INTEGER NOT NULL, last_seq INTEGER NOT NULL, n INTEGER NOT NULL) WITHOUT ROWID")
        for record in self.source_rows(source):
            seq, original_row = record[:2]
            require(seq == original_row, "Duplicate Rows requires complete original source order")
            key = self.typed_tuple_key([record[2+i] for i in indices],dtypes,missing_policy,original_row)
            self.db.execute("INSERT INTO duplicate_keys VALUES(?,?,?,1) ON CONFLICT(key) DO UPDATE SET last_seq=excluded.last_seq,n=n+1",(key,seq,seq))
        groups, duplicate_groups, duplicate_rows = self.db.execute("SELECT COUNT(*),COALESCE(SUM(n>1),0),COALESCE(SUM(n-1),0) FROM duplicate_keys").fetchone()
        require(retention != "error" or not duplicate_rows, f"Duplicate Rows found {duplicate_rows} excess rows in {duplicate_groups} keys (retention=error)")
        chosen = "last_seq" if retention == "last" else "first_seq"
        self.options["duplicate_effective_keys"] = self.host.tcl_arg(keys)
        self.options["duplicate_group_count"] = groups
        self.options["duplicate_repeated_groups"] = duplicate_groups
        self.options["duplicate_removed_rows"] = duplicate_rows
        self.options["duplicate_key_semantics"] = "Exact ordered typed tuple; signed zeros equal; infinity equal only by sign; empty string/NaN/blank governed by missing_policy; no trimming, tolerance or hash key"
        self.options["duplicate_order_policy"] = "Retained complete original tuples in ascending original row ordinal"
        query = f"SELECT a.*,g.n FROM {source['table']} a JOIN duplicate_keys g ON a.seq=g.{chosen} ORDER BY a.seq"
        for record in self.db.execute(query):
            yield list(record[2:-1]) + [record[-1],record[1]]

    def partition_groups(self,source,indices,dtypes,missing,operation,max_groups=None):
        """One exact structural partition owner for row grouping and aggregation."""
        self.db.execute("CREATE TABLE group_keys (key BLOB PRIMARY KEY, gid INTEGER NOT NULL UNIQUE, n INTEGER NOT NULL) WITHOUT ROWID")
        self.db.execute("CREATE TABLE group_members (seq INTEGER PRIMARY KEY, gid INTEGER NOT NULL)")
        next_gid = 0
        for record in self.source_rows(source):
            seq, original_row = record[:2]
            require(seq == original_row, f"{operation} requires complete original source order")
            key = self.typed_tuple_key([record[2+i] for i in indices],dtypes,missing,original_row,operation)
            gid,n = self.db.execute("INSERT INTO group_keys VALUES(?,?,1) ON CONFLICT(key) DO UPDATE SET n=n+1 RETURNING gid,n",(key,next_gid)).fetchone()
            if n==1:
                next_gid += 1
                require(max_groups is None or next_gid <= max_groups, f"{operation} supports at most {max_groups} groups per recipe")
            self.db.execute("INSERT INTO group_members VALUES(?,?)",(seq,gid))
        groups, members, multi = self.db.execute("SELECT COUNT(*),COALESCE(SUM(n),0),COALESCE(SUM(n>1),0) FROM group_keys").fetchone()
        require(members == source["row_count"] and groups == next_gid, f"{operation} membership is inconsistent")
        return groups,members,multi

    def group_rows(self):
        require(self.op == "project_variables" and len(self.sources)==1, "Group Rows requires one complete source")
        source = self.sources[0]
        schema = [dict(v) for v in source["schema"]]
        ids = [v["variable_id"] for v in schema]
        opt = self.dictionary(self.option("group_rows"))
        keys = list(self.sequence(opt["key_variable_ids"]))
        require(keys and len(set(keys))==len(keys) and all(k in ids for k in keys), "Unknown or duplicate Group Rows key Variable IDs")
        indices = [ids.index(k) for k in keys]
        dtypes = [str(schema[i]["dtype"]) for i in indices]
        require(all(t in ("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string") for t in dtypes), "Unsupported Group Rows key dtype")
        missing, order = opt["missing_policy"],opt["order"]
        require(missing in ("reject","equal","distinct") and order in ("original","grouped"), "Invalid Group Rows policy")
        outputs = [opt[k] for k in ("group_variable_id","count_variable_id","source_row_variable_id")]
        require(len(set(outputs))==3 and not set(outputs).intersection(ids), "Group Rows output Variable IDs collide")
        generated=[]
        for identifier,label in zip(outputs,("Group ID (first occurrence, zero based)","Number of source rows in group","Original source row ordinal (zero based)")):
            self.host.call("::GX::datasetPublicationV2ValidateId", "variable", identifier)
            field = self.field(identifier,"uint64","1")
            field["display_label"] = label
            generated.append(field)
        self.schema = schema + generated
        groups, members, multi = self.partition_groups(source,indices,dtypes,missing,"Group Rows")
        self.options["group_rows_group_count"] = groups
        self.options["group_rows_member_count"] = members
        self.options["group_rows_repeated_groups"] = multi
        self.options["group_rows_key_semantics"] = "Exact ordered typed tuple; signed zeros equal; infinity equal only by sign; empty string/NaN/blank governed by missing_policy"
        self.options["group_rows_id_policy"] = "Zero-based contiguous group IDs by first occurrence in immediate source; same IDs under either output order"
        self.options["group_rows_order_policy"] = "Original row order" if order=="original" else "Group ID order; original row order within each group"
        if order=="grouped":
            self.db.execute("CREATE INDEX group_members_group_order ON group_members(gid,seq)")
        order_sql = "m.seq" if order=="original" else "m.gid,m.seq"
        query = f"SELECT a.*,m.gid,g.n FROM group_members m JOIN {source['table']} a ON a.seq=m.seq JOIN group_keys g ON g.gid=m.gid ORDER BY {order_sql}"
        for record in self.db.execute(query):
            yield list(record[2:-2]) + [record[-2],record[-1],record[1]]

    def grouped_aggregation(self):
        from gxtxt_script_bridge_server import NumericArray
        import numpy as np
        require(self.op=="project_variables" and len(self.sources)==1,"Grouped Aggregation requires one complete source")
        source=self.sources[0]
        require(1<=source["row_count"]<=1000000,"Grouped Aggregation supports 1..1000000 source rows")
        schema=source["schema"];ids=[v["variable_id"] for v in schema]
        opt=self.dictionary(self.option("grouped_aggregation"))
        keys=list(self.sequence(opt["key_variable_ids"]))
        require(keys and len(set(keys))==len(keys) and all(k in ids for k in keys),"Unknown or duplicate Grouped Aggregation key Variable IDs")
        value_id=opt["value_variable_id"]
        require(value_id in ids and value_id not in keys,"Unknown or conflicting Grouped Aggregation value Variable ID")
        indices=[ids.index(k) for k in keys];dtypes=[str(schema[i]["dtype"]) for i in indices]
        require(all(t in ("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string") for t in dtypes),"Unsupported Grouped Aggregation key dtype")
        vi=ids.index(value_id);spec=schema[vi]
        require(spec["dtype"] in ("float32","float64","int8","int16","int32","uint8","uint16","uint32"),"Grouped Aggregation value must be float32/64 or up to 32-bit integer; explicitly convert other types")
        require(spec.get("value_kind","number")=="number","Grouped Aggregation requires a numerical measurement Variable")
        require(not any(spec.get(k) for k in ("canonical_unit","to_canonical","from_canonical","time_origin")) and spec.get("time_reference","") in ("","elapsed"),"Normalize calibrated or absolute-time values before Grouped Aggregation")
        unit=spec.get("unit","")
        require(bool(unit),"Grouped Aggregation requires an explicit linear value unit; use 1 for dimensionless")
        # CORE Unit Registry owns physical addition admission. No local unit algebra.
        plan=self.dictionary(self.host.call("::GX::unitRegistryArithmeticPlan","+",unit,unit))
        require(plan["output_unit"]==unit and float(plan["left_scale"])==1.0 and float(plan["right_scale"])==1.0,"Grouped Aggregation requires homogeneous value units")
        prefix=opt["prefix"]
        suffixes=("group_id","n_total","n_valid","n_excluded","sum","mean","sum_defined","mean_defined","first_source_row")
        outputs=[prefix+x for x in suffixes]
        require(not set(outputs).intersection(ids),"Grouped Aggregation output Variable IDs collide")
        for identifier in outputs:self.host.call("::GX::datasetPublicationV2ValidateId","variable",identifier)
        self.schema=[]
        for i in indices:
            key_spec=dict(schema[i])
            # Key representatives are identifiers, not newly sampled coordinates.
            key_spec.update(semantic_role="auxiliary",coordinate_role="auxiliary",coordinate_variable_ids="")
            self.schema.append(key_spec)
        for suffix,identifier in zip(suffixes,outputs):
            dtype="float64" if suffix in ("sum","mean") else "bool" if suffix.endswith("_defined") else "uint64"
            field=self.field(identifier,dtype,unit if dtype=="float64" else "" if dtype=="bool" else "1","data" if dtype=="float64" else "auxiliary")
            self.schema.append(field)
        missing=opt["missing_policy"];nonfinite=opt["nonfinite_policy"]
        require(missing in ("reject","equal","distinct") and nonfinite in ("omit","error"),"Invalid Grouped Aggregation policy")
        groups,members,multi=self.partition_groups(source,indices,dtypes,missing,"Grouped Aggregation",256)
        self.db.execute("CREATE INDEX group_members_group_order ON group_members(gid,seq)")
        total_valid=0;total_excluded=0;undefined_sum=0;undefined_mean=0
        numeric=self.host.modules["NUMERIC_API_v1"]
        semantics=self.host.modules["STATISTICAL_RESULT_SEMANTICS_API_v1"]
        for gid,n in self.db.execute("SELECT gid,n FROM group_keys ORDER BY gid"):
            query=f"SELECT a.* FROM group_members m JOIN {source['table']} a ON a.seq=m.seq WHERE m.gid=? ORDER BY m.seq"
            values=[];first=None
            for record in self.db.execute(query,(gid,)):
                if first is None:first=record
                raw=record[2+vi]
                values.append(math.nan if raw is None else float(raw))
            require(first is not None and len(values)==n,"Grouped Aggregation group membership changed")
            all_values=np.asarray(values,dtype=np.float64)
            finite=all_values[np.isfinite(all_values)]
            valid=len(finite);excluded=n-valid
            require(nonfinite!="error" or excluded==0,f"Grouped Aggregation group {gid} contains nonfinite values")
            # Fast existing Numeric reduction for finite data. Existing explicit
            # empty-descriptive-group contract supplies undefined estimates at n=0.
            if valid:
                operation="reduce_summary"
                raw_result=numeric.invoke(self.host,operation,[NumericArray(finite),{}])
            else:
                operation="statistics"
                raw_result=numeric.invoke(self.host,operation,[NumericArray(all_values),{"nonfinite":"omit","empty_policy":"undefined"}])
            result=semantics.invoke(self.host,"from_numeric",["math.numeric.summary",operation,raw_result,{"y_unit":unit,"sampling_model":"unspecified","mean_se_model":"none"},{},{"producer":"core.dataset_transform","source_dataset_id":source["dataset_id"],"source_variable_id":value_id}])
            quantities=result["quantities"]
            count=quantities["n"]
            require(count["status"]=="value" and int(count["value"])==valid,"Numeric and semantic observation counts differ")
            estimates=[];flags=[]
            for key in ("sum","mean"):
                item=quantities[key]
                require(item["unit"]==unit,"Statistical semantics returned an unexpected response unit")
                defined=item["status"]=="value"
                require(defined or item["status"]=="undefined","Grouped Aggregation numerical result is unavailable")
                estimate=float(item["value"]) if defined else math.nan
                require(not defined or math.isfinite(estimate),"Grouped Aggregation returned a nonfinite defined value")
                estimates.append(estimate);flags.append(int(defined))
            total_valid+=valid;total_excluded+=excluded
            undefined_sum+=1-flags[0];undefined_mean+=1-flags[1]
            yield [first[2+i] for i in indices]+[gid,n,valid,excluded,*estimates,*flags,first[1]]
        self.options["aggregation_group_count"]=groups
        self.options["aggregation_source_rows"]=members
        self.options["aggregation_valid_rows"]=total_valid
        self.options["aggregation_excluded_rows"]=total_excluded
        self.options["aggregation_undefined_sum_groups"]=undefined_sum
        self.options["aggregation_undefined_mean_groups"]=undefined_mean
        self.options["aggregation_value_unit"]=unit
        self.options["aggregation_authority"]="NUMERIC_API_v1 reduce_summary; statistics for zero valid values; STATISTICAL_RESULT_SEMANTICS_API_v1 math.numeric.summary; Unit Registry arithmetic_plan"
        self.options["aggregation_order_policy"]="Group ID in first-appearance order; first source key tuple is representative"
        self.options["aggregation_inference"]="Descriptive finite-observation reductions only; no independence, standard error or confidence interval"

    def pivot_long_wide(self):
        require(self.op=="project_variables" and len(self.sources)==1,"Pivot Long Wide requires one complete source")
        source=self.sources[0]
        require(1<=source["row_count"]<=1000000,"Pivot Long Wide supports 1..1000000 source rows")
        schema=source["schema"];ids=[v["variable_id"] for v in schema]
        opt=self.dictionary(self.option("pivot_long_wide"))
        rk=list(self.sequence(opt["row_key_ids"]));ck=list(self.sequence(opt["column_key_ids"]))
        vid=opt["value_variable_id"]
        all_ids=rk+ck+[vid]
        require(rk and ck and len(set(all_ids))==len(all_ids) and all(k in ids for k in all_ids),"Unknown or conflicting Pivot Long Wide Variable IDs")
        ri=[ids.index(k) for k in rk];ci=[ids.index(k) for k in ck];vi=ids.index(vid)
        supported=("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string")
        require(all(schema[i]["dtype"] in supported for i in ri+ci+[vi]),"Unsupported Pivot Long Wide dtype")
        groups,members,_=self.partition_groups(source,ri,[schema[i]["dtype"] for i in ri],"reject","Pivot Long Wide row")
        self.db.execute("CREATE TABLE pivot_column_keys (key BLOB PRIMARY KEY, cid INTEGER NOT NULL UNIQUE, first_seq INTEGER NOT NULL) WITHOUT ROWID")
        self.db.execute("CREATE TABLE pivot_cells (rid INTEGER NOT NULL,cid INTEGER NOT NULL,seq INTEGER NOT NULL UNIQUE,PRIMARY KEY(rid,cid)) WITHOUT ROWID")
        next_cid=0
        query=f"SELECT a.*,m.gid FROM {source['table']} a JOIN group_members m ON a.seq=m.seq ORDER BY a.seq"
        for record in self.db.execute(query):
            seq,ordinal=record[:2];rid=record[-1]
            key=self.typed_tuple_key([record[2+i] for i in ci],[schema[i]["dtype"] for i in ci],"reject",ordinal,"Pivot Long Wide column")
            prior=self.db.execute("SELECT cid FROM pivot_column_keys WHERE key=?",(key,)).fetchone()
            if prior is None:
                require(next_cid<128,"Pivot Long Wide supports at most 128 column categories")
                cid=next_cid;next_cid+=1
                self.db.execute("INSERT INTO pivot_column_keys VALUES(?,?,?)",(key,cid,seq))
            else:cid=prior[0]
            try:
                self.db.execute("INSERT INTO pivot_cells VALUES(?,?,?)",(rid,cid,seq))
            except sqlite3.IntegrityError:
                raise ValueError(f"Duplicate Pivot Long Wide cell at source row {ordinal}; aggregate or select explicitly first") from None
            raw=record[2+vi]
            require(raw is not None or schema[vi]["dtype"].startswith("float"),f"Pivot Long Wide cannot represent missing typed value at source row {ordinal}")
        cells=groups*next_cid
        require(cells<=2000000,"Pivot Long Wide supports at most 2000000 output value cells")
        absent=cells-members
        require(opt["absent_policy"]=="masked" or absent==0,f"Pivot Long Wide has {absent} absent cells; choose masked explicitly")
        self.schema=[]
        for i in ri:
            key_spec=dict(schema[i])
            key_spec.update(semantic_role="auxiliary",coordinate_role="auxiliary",coordinate_variable_ids="")
            self.schema.append(key_spec)
        mapping=[]
        prefix=opt["prefix"]
        spec=schema[vi];dtype=spec["dtype"]
        names=set(ids)
        for cid,first_seq in self.db.execute("SELECT cid,first_seq FROM pivot_column_keys ORDER BY cid"):
            base=f"{prefix}{cid:03d}"
            exists_id=base+"_exists";ordinal_id=base+"_source_row"
            require(not {base,exists_id,ordinal_id}.intersection(names),"Pivot Long Wide output Variable IDs collide")
            names.update((base,exists_id,ordinal_id))
            for identifier in (base,exists_id,ordinal_id):self.host.call("::GX::datasetPublicationV2ValidateId","variable",identifier)
            rep=self.db.execute(f"SELECT * FROM {source['table']} WHERE seq=?",(first_seq,)).fetchone()
            key_values=[str(rep[2+i]) for i in ci]
            label=" | ".join(f"{key}={value}" for key,value in zip(ck,key_values))
            value=self.field(base,dtype,spec.get("unit",""),"auxiliary")
            for field in ("value_kind","value_format","decimal_separator","canonical_unit","to_canonical","from_canonical","time_origin","time_reference"):
                if field in spec:value[field]=spec[field]
            value["display_label"]=label[:240]
            value["semantic_reason"]="Pivot value; consult corresponding exists and source row columns"
            exists=self.field(exists_id,"bool")
            ordinal=self.field(ordinal_id,"int64","1")
            self.schema.extend((value,exists,ordinal))
            mapping.append(dict(column_index=cid,column_key_values=key_values,value_variable_id=base,exists_variable_id=exists_id,source_row_variable_id=ordinal_id,first_source_row=first_seq))
            self.bundle_auxiliary_mapping.append(dict(source_dataset_id=source["dataset_id"],source_variable_id=vid,member_id=source["member_id"],output_variable_id=base))
        # Keep a canonical descriptor of the input roles for a future inverse.
        keep=("variable_id","dtype","unit","value_kind","value_format","decimal_separator","canonical_unit","to_canonical","from_canonical","time_origin","time_reference","semantic_role","coordinate_role","coordinate_variable_ids","name","display_label")
        self.options["pivot_input_variables"]=[{k:v for k,v in schema[i].items() if k in keep} for i in ri+ci+[vi]]
        self.options["pivot_column_map"]=mapping
        self.options["pivot_row_count"]=groups
        self.options["pivot_column_count"]=next_cid
        self.options["pivot_present_cells"]=members
        self.options["pivot_absent_cells"]=absent
        self.options["pivot_order_policy"]="Rows and column categories in first-appearance order; source row ordinals retained per cell"
        self.options["pivot_key_policy"]="Exact typed tuple, missing keys rejected, signed zeros equal, infinity by sign; first representatives"
        self.options["pivot_duplicate_policy"]="error; no aggregation"
        self.options["pivot_cell_policy"]="exists=false means absent (typed placeholder); true means source row exists, not finite; source ordinal -1 if absent"
        placeholder="NaN" if dtype.startswith("float") else "" if dtype=="string" else 0
        query=f"SELECT p.rid,p.cid,a.* FROM pivot_cells p JOIN {source['table']} a ON p.seq=a.seq ORDER BY p.rid,p.cid"
        for rid,records in itertools.groupby(self.db.execute(query),key=lambda r:r[0]):
            block=list(records)
            first=min(block,key=lambda r:r[3])
            row=[first[4+i] for i in ri]
            by_column={r[1]:r for r in block}
            for cid in range(next_cid):
                r=by_column.get(cid)
                row.extend([r[4+vi],1,r[3]] if r is not None else [placeholder,0,-1])
            yield row

    def pivot_wide_long(self):
        require(self.op=="project_variables" and len(self.sources)==1,"Pivot Wide Long requires one complete source")
        source=self.sources[0]
        require(1<=source["row_count"]<=1000000,"Pivot Wide Long supports 1..1000000 wide rows")
        schema=source["schema"];ids=[v["variable_id"] for v in schema]
        opt=self.dictionary(self.option("pivot_wide_long"))
        mode=opt["mode"];prefix=opt["lineage_prefix"]
        supported=("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64","bool","string")
        representation=("dtype","unit","value_kind","value_format","decimal_separator","canonical_unit","to_canonical","from_canonical","time_origin","time_reference")
        def compatible(a,b):
            return all(str(a.get(k,""))==str(b.get(k,"")) for k in representation)
        def output_spec(spec,identifier=None):
            new=dict(spec)
            if identifier is not None:new.update(variable_id=identifier,name=identifier,canonical=identifier,display_label=identifier.replace("_"," "))
            new.update(rank=1,dimension_ids="row",axis_kind="explicit",semantic_role="auxiliary",coordinate_role="auxiliary",coordinate_variable_ids="")
            return new
        def add_mapping(vid,out):
            self.bundle_auxiliary_mapping.append(dict(source_dataset_id=source["dataset_id"],member_id=source["member_id"],source_variable_id=vid,output_variable_id=out))
        def check_new(new_ids,base_ids):
            require(len(set(new_ids))==len(new_ids) and not set(new_ids).intersection(base_ids),"Pivot Wide Long output Variable IDs collide")
            for identifier in new_ids:self.host.call("::GX::datasetPublicationV2ValidateId","variable",identifier)
        lineage_ids=[prefix+"wide_row",prefix+"wide_variable_id"]
        if mode=="explicit_columns":
            keys=list(self.sequence(opt["row_key_ids"]));values=list(self.sequence(opt["wide_value_ids"]))
            require(keys and values and len(set(keys+values))==len(keys+values) and all(k in ids for k in keys+values),"Unknown or conflicting Pivot Wide Long Variable IDs")
            require(len(values)<=128 and source["row_count"]*len(values)<=2000000,"Pivot Wide Long exceeds 128 value columns or 2000000 output rows")
            ri=[ids.index(k) for k in keys];vi=[ids.index(k) for k in values]
            base=schema[vi[0]]
            require(all(schema[i]["dtype"] in supported for i in ri+vi),"Unsupported Pivot Wide Long dtype")
            require(all(compatible(schema[i],base) for i in vi),"Pivot Wide Long requires identical value dtype, unit and representation; normalize explicitly")
            cat=opt["category_variable_id"];val=opt["value_variable_id"]
            check_new([cat,val]+lineage_ids,ids)
            self.schema=[output_spec(schema[i]) for i in ri]+[self.field(cat,"string"),output_spec(base,val),self.field(lineage_ids[0],"uint64","1"),self.field(lineage_ids[1],"string")]
            for k in keys:add_mapping(k,k)
            for k in values:add_mapping(k,val)
            self.options["unpivot_value_map"]=[dict(wide_variable_id=k,category_value=k) for k in values]
            self.options["unpivot_order_policy"]="Wide row order, then explicit value Variable order; no automatic missing-cell exclusion"
            self.options["unpivot_output_rows"]=source["row_count"]*len(values)
            self.options["unpivot_absent_skipped"]=0
            for record in self.source_rows(source):
                require(record[0]==record[1],"Pivot Wide Long requires complete original source order")
                for i,k in zip(vi,values):
                    raw=record[2+i]
                    require(raw is not None or base["dtype"].startswith("float"),"Pivot Wide Long cannot represent a missing typed value")
                    yield [record[2+j] for j in ri]+[k,raw,record[1],k]
            return
        require(mode=="restore_pivot","Invalid Pivot Wide Long mode")
        env=self.dictionary(self.request.get("_pivot_inverse",""))
        require(env,"restore_pivot requires a direct CORE Pivot Long Wide Dataset")
        oldopt=self.dictionary(env["pivot_long_wide"])
        rk=list(self.sequence(oldopt["row_key_ids"]));ck=list(self.sequence(oldopt["column_key_ids"]))
        val=oldopt["value_variable_id"]
        input_ids=rk+ck+[val]
        specs=[self.dictionary(item) for item in self.sequence(env["pivot_input_variables"])]
        require(len(specs)==len(input_ids) and [v["variable_id"] for v in specs]==input_ids and len(set(input_ids))==len(input_ids),"Invalid pivot input descriptor")
        require(all(v["dtype"] in supported for v in specs),"Unsupported pivot input dtype")
        require(all(k in ids for k in rk),"Missing pivot row key Variable")
        ri=[ids.index(k) for k in rk]
        require(all(compatible(schema[i],v) for i,v in zip(ri,specs)),"Pivot row key schema differs from receipt")
        n=int(env["pivot_present_cells"]);absent=int(env["pivot_absent_cells"]);nc=int(env["pivot_column_count"])
        require(1<=nc<=128 and 1<=n<=1000000 and source["row_count"]==int(env["pivot_row_count"]) and source["row_count"]*nc==n+absent<=2000000,"Pivot source shape differs from receipt")
        fingerprints=[self.dictionary(item) for item in self.sequence(env["source_fingerprints"])]
        require(len(fingerprints)==1 and int(fingerprints[0]["row_count"])==n,"Pivot source lineage differs from receipt")
        entries=[self.dictionary(item) for item in self.sequence(env["pivot_column_map"])]
        require(len(entries)==nc,"Pivot column map size differs from receipt")
        expected=list(rk);maps=[];seen=set()
        for cid,entry in enumerate(entries):
            wide=entry["value_variable_id"];flag=entry["exists_variable_id"];ordinal=entry["source_row_variable_id"]
            base=f"{oldopt['prefix']}{cid:03d}"
            require(int(entry["column_index"])==cid and [wide,flag,ordinal]==[base,base+"_exists",base+"_source_row"],"Invalid pivot category mapping")
            expected.extend((wide,flag,ordinal))
            require(all(k in ids for k in (wide,flag,ordinal)),"Pivot mapped Variable is missing")
            w,f,o=(ids.index(k) for k in (wide,flag,ordinal))
            require(compatible(schema[w],specs[-1]) and schema[f]["dtype"]=="bool" and schema[o]["dtype"]=="int64" and schema[o].get("unit","")=="1","Pivot value, mask or ordinal schema differs from receipt")
            raw=list(self.sequence(entry["column_key_values"]))
            require(len(raw)==len(ck),"Pivot category tuple shape differs from receipt")
            category=[self.typed(x,spec) for x,spec in zip(raw,specs[len(rk):-1])]
            catkey=self.typed_tuple_key(category,[v["dtype"] for v in specs[len(rk):-1]],"reject",cid,"Pivot Wide Long column")
            require(catkey not in seen,"Duplicate pivot category in receipt");seen.add(catkey)
            maps.append((w,f,o,category,wide,int(entry["first_source_row"])))
        require(ids==expected,"Pivot wide source schema/order differs from receipt")
        lineage_ids.append(prefix+"original_row")
        check_new(lineage_ids,ids+input_ids)
        self.schema=[output_spec(v) for v in specs]+[self.field(lineage_ids[0],"uint64","1"),self.field(lineage_ids[1],"string"),self.field(lineage_ids[2],"uint64","1")]
        for k in rk:add_mapping(k,k)
        for w,f,o,category,wide,first in maps:add_mapping(wide,val)
        self.db.execute("CREATE TABLE inverse_cells (original_row INTEGER PRIMARY KEY,seq INTEGER NOT NULL,cid INTEGER NOT NULL)")
        self.db.execute("CREATE TABLE inverse_row_keys (key BLOB PRIMARY KEY) WITHOUT ROWID")
        firsts=[None]*nc;absent_seen=0;present_seen=0
        dtype=specs[-1]["dtype"];rdtypes=[v["dtype"] for v in specs[:len(rk)]]
        for record in self.source_rows(source):
            seq,ordinal=record[:2]
            require(seq==ordinal,"Pivot Wide Long requires complete original source order")
            rowkey=self.typed_tuple_key([record[2+j] for j in ri],rdtypes,"reject",ordinal,"Pivot Wide Long row")
            try:self.db.execute("INSERT INTO inverse_row_keys VALUES(?)",(rowkey,))
            except sqlite3.IntegrityError:raise ValueError("Duplicate restored pivot row key") from None
            row_present=0
            for cid,(w,f,o,category,wide,first) in enumerate(maps):
                raw,flag,orig=record[2+w],record[2+f],record[2+o]
                require(flag in (0,1) and orig is not None,"Invalid pivot mask or ordinal")
                if flag==0:
                    require(orig==-1,"Absent pivot cell must have ordinal -1")
                    placeholder=(raw is None or math.isnan(float(raw))) if dtype.startswith("float") else raw=="" if dtype=="string" else raw is not None and int(raw)==0
                    require(placeholder,"Absent pivot cell must retain its typed placeholder")
                    absent_seen+=1;continue
                require(0<=orig<n and (raw is not None or dtype.startswith("float")),"Invalid present pivot cell ordinal or value")
                try:self.db.execute("INSERT INTO inverse_cells VALUES(?,?,?)",(orig,seq,cid))
                except sqlite3.IntegrityError:raise ValueError("Duplicate pivot original row ordinal") from None
                present_seen+=1;row_present+=1
                firsts[cid]=orig if firsts[cid] is None else min(orig,firsts[cid])
            require(row_present>0,"Pivot wide row has no present cells")
        require(present_seen==n and absent_seen==absent and firsts==[entry[5] for entry in maps],"Pivot cell counts or first-occurrence ordinals differ from receipt")
        # n unique integers in [0,n) imply every original ordinal occurs once.
        self.options["unpivot_value_map"]=[dict(wide_variable_id=entry[4],category_values=entries[i]["column_key_values"]) for i,entry in enumerate(maps)]
        self.options["unpivot_output_rows"]=n
        self.options["unpivot_absent_skipped"]=absent
        self.options["unpivot_order_policy"]="Ascending original Long source row ordinal; only present cells"
        self.options["unpivot_original_source"]=fingerprints[0]
        self.options["unpivot_key_policy"]="First representative per exact key; excluded source columns and equivalent key representations are not reconstructed"
        query=f"SELECT i.original_row,i.cid,a.* FROM inverse_cells i JOIN {source['table']} a ON i.seq=a.seq ORDER BY i.original_row"
        for record in self.db.execute(query):
            original,cid=record[:2]
            w,f,o,category,wide,first=maps[cid]
            yield [record[4+j] for j in ri]+category+[record[4+w],record[3],wide,original]

    def split_intervals(self):
        require(len(self.sources)==1,"Split by Intervals requires one complete source")
        source=self.sources[0]
        schema=[dict(v) for v in source["schema"]]
        ids=[v["variable_id"] for v in schema]
        opt=self.dictionary(self.option("split_intervals"))
        outputs=self.dictionary(self.output["member_outputs"])
        require(1<=len(outputs)<=128 and 1<=source["row_count"]<=1000000,"Split by Intervals supports 1..1000000 source rows and 1..128 parts")
        require(source["row_count"]*len(outputs)<=20000000,"Split by Intervals supports at most 20000000 row/interval tests")
        ordinal_id=opt["row_variable_id"]
        require(ordinal_id not in ids,"Split by Intervals ordinal Variable ID collides")
        self.host.call("::GX::datasetPublicationV2ValidateId","variable",ordinal_id)
        self.schema=schema+[self.field(ordinal_id,"uint64","1")]
        mode=opt["mode"];axis=opt["axis_variable_id"];parts=[]
        if mode=="coordinate":
            require(axis in ids,"Unknown Split by Intervals axis Variable ID")
            ai=ids.index(axis);dtype=schema[ai]["dtype"]
            require(dtype.startswith(("float","int","uint")),"Split by Intervals axis must be a real numeric Variable")
            integral=dtype.startswith(("int","uint"))
            def bound(raw):
                raw=str(raw)
                if integral:
                    require(re.fullmatch(r"[+-]?[0-9]+",raw),"Integer interval bounds require exact decimal integers")
                    number=int(raw)
                    require(-2**64<=number<=2**64,"Integer interval bound exceeds supported range")
                else:
                    number=float(raw)
                    require(math.isfinite(number),"Interval bounds must be finite")
                return number
            requested=[self.dictionary(item) for item in self.sequence(opt["intervals"])]
            require(len(requested)==len(outputs),"Interval mapping length differs")
            for i,(member,item) in enumerate(zip(outputs,requested)):
                lo,hi=bound(item["start"]),bound(item["end"])
                require(lo<hi,"Interval end must be greater than start")
                closed=opt["boundary_policy"]=="last_closed" and i==len(requested)-1
                parts.append(dict(member_id=member,start=str(lo),end=str(hi),upper_inclusive=int(closed),lo=lo,hi=hi))
            if opt["boundary_policy"]=="last_closed":
                require(parts[-1]["hi"]==max(p["hi"] for p in parts),"last_closed requires final declared interval to have greatest end")
            self.options["split_axis_unit"]=schema[ai].get("unit","")
            self.options["split_selection_authority"]="Existing safe row predicates greater_equal and less_than/less_equal; original source numeric units"
            for p in parts:
                p["filters"]=[dict(filter_variable_id=axis,predicate="greater_equal",value=p["start"]),dict(filter_variable_id=axis,predicate="less_equal" if p["upper_inclusive"] else "less_than",value=p["end"])]
        else:
            require(mode=="temporal_set","Invalid Split by Intervals mode")
            env=self.dictionary(self.request.get("_interval_resolution",""))
            require(env,"Missing CORE Temporal Set resolution")
            members=[self.dictionary(item) for item in self.sequence(env["members"])]
            require(len(members)==len(outputs),"Temporal Set member mapping differs")
            for member,item in zip(outputs,members):
                lo=int(item["row_start"]);hi=lo+int(item["row_count"])
                require(0<=lo<=hi<=source["row_count"],"Resolved Temporal Set member is outside source")
                parts.append(dict(member_id=member,temporal_member_id=item["member_id"],row_start=lo,row_count=hi-lo,requested_time_start=item["requested_time_start"],requested_time_end=item["requested_time_end"],start=item["time_start"],end=item["time_end"],upper_inclusive=0,lo=lo,hi=hi))
            self.options["split_temporal_resolution"]=env
            self.options["split_selection_authority"]="TEMPORAL_SET_API_v1 resolved row ranges"
        if opt["overlap_policy"]=="reject":
            for i,a in enumerate(parts):
                for b in parts[:i]:
                    lower=max(a["lo"],b["lo"]);upper=min(a["hi"],b["hi"])
                    intersects=lower<upper or (lower==upper and a["lo"]<=lower and b["lo"]<=lower and (lower<a["hi"] or a["upper_inclusive"]) and (lower<b["hi"] or b["upper_inclusive"]))
                    require(not intersects,"Split by Intervals overlapping intervals require allow")
        unassigned=overlap=nonfinite=assignments=0
        counts={m:0 for m in outputs}
        for record in self.source_rows(source):
            seq,ordinal=record[:2]
            require(seq==ordinal,"Split by Intervals requires complete original source order")
            row=list(record[2:])
            if mode=="coordinate":
                raw=row[ai]
                valid=raw is not None and (integral or math.isfinite(float(raw)))
                if not valid:
                    nonfinite+=1
                    require(opt["nonfinite_policy"]=="omit",f"Nonfinite Split by Intervals axis at source row {ordinal}")
                    unassigned+=1;continue
                values={axis:raw}
                chosen=[p for p in parts if self.matches(values,{"member_id":source["member_id"]},ordinal,p["filters"],set())]
            else:
                chosen=[p for p in parts if p["lo"]<=ordinal<p["hi"]]
            unassigned+=int(not chosen);overlap+=int(len(chosen)>1)
            for part in chosen:
                member=part["member_id"]
                counts[member]+=1;assignments+=1
                self.split_member=member
                yield row+[ordinal]
        for p in parts:
            require(counts[p["member_id"]]>0,f"Split by Intervals empty part {p['member_id']}; no Dataset published")
        self.options["split_interval_parts"]=[dict({k:v for k,v in p.items() if k not in ("lo","hi","filters")},dataset_id=outputs[p["member_id"]],output_rows=counts[p["member_id"]]) for p in parts]
        self.options["split_unassigned_rows"]=unassigned
        self.options["split_overlapping_rows"]=overlap
        self.options["split_nonfinite_rows"]=nonfinite
        self.options["split_total_assignments"]=assignments
        self.options["split_order_policy"]="Declared part order; original source row order within each part; combined plan stream follows source row then part order"

    def transpose_table(self):
        # Numeric owns the actual transpose. This adapter owns only schema,
        # exactness admission, ordered labels and the canonical table layout.
        from gxtxt_script_bridge_server import NumericArray
        import numpy as np
        require(self.op=="project_variables" and len(self.sources)==1,"Transpose Table requires one complete source")
        source=self.sources[0]
        opt=self.dictionary(self.option("transpose_table"))
        schema=source["schema"];ids=[v["variable_id"] for v in schema]
        keys=list(self.sequence(opt["value_variable_ids"]))
        require(keys and len(set(keys))==len(keys) and all(k in ids for k in keys),"Unknown or duplicate Transpose Table value Variable IDs")
        nr=source["row_count"];nc=len(keys)
        require(1<=nr<=256 and 1<=nc<=1024,"Transpose Table supports 1..256 source rows and 1..1024 value columns")
        vi=[ids.index(k) for k in keys];specs=[schema[i] for i in vi]
        base=specs[0];dtype=base["dtype"];unit=base.get("unit","")
        require(dtype in ("float32","float64","int8","int16","int32","int64","uint8","uint16","uint32","uint64"),"Transpose Table requires real numeric value Variables")
        representation=("dtype","unit","value_kind","value_format","decimal_separator","canonical_unit","to_canonical","from_canonical","time_origin","time_reference")
        require(all(all(str(v.get(k,""))==str(base.get(k,"")) for k in representation) for v in specs),"Transpose Table requires identical value dtype, unit and representation; normalize explicitly")
        require(unit and base.get("value_kind","number")=="number","Transpose Table requires a declared unit (1 for dimensionless) and numerical values")
        require(not any(base.get(k) for k in ("canonical_unit","to_canonical","from_canonical","time_origin")) and base.get("time_reference","") in ("","elapsed"),"Normalize calibrated or absolute-time values before Transpose Table")
        label_id=opt["row_label_id"];li=None
        if label_id:
            require(label_id in ids and label_id not in keys,"Unknown or conflicting Transpose Table row label Variable ID")
            li=ids.index(label_id)
            require(schema[li]["dtype"]=="string","Transpose Table row label must be a string Variable")
        policy=opt["id_policy"];row_id=opt["output_row_id"];label_out=row_id+"_label"
        require(policy in ("ordinal","label_ids") and (policy!="label_ids" or li is not None),"Invalid Transpose Table ID policy or missing row label")
        generated=[];names={row_id,label_out};row_map=[]
        matrix=np.empty((nr,nc),dtype=np.float64)
        integral=dtype.startswith(("int","uint"))
        for index,record in enumerate(self.source_rows(source)):
            seq,ordinal=record[:2]
            require(seq==ordinal==index and index<nr,"Transpose Table requires complete original source order")
            label=str(record[2+li]) if li is not None else str(ordinal)
            identifier=f"{opt['prefix']}{ordinal:03d}" if policy=="ordinal" else label
            require(identifier and identifier not in names,"Transpose Table output Variable IDs collide or row label is empty")
            validated=self.host.call("::GX::datasetPublicationV2ValidateId","variable",identifier)
            require(str(validated)==identifier,"Transpose Table row label is not an exact Variable ID")
            names.add(identifier);generated.append(identifier)
            row_map.append(dict(source_row_ordinal=ordinal,source_row_label=label,output_variable_id=identifier))
            for j,i in enumerate(vi):
                raw=record[2+i]
                require(raw is not None,"Transpose Table requires finite values")
                if integral:
                    exact=int(raw);number=float(exact)
                    require(int(number)==exact,"Transpose Table integer value is not exactly representable in Numeric binary64")
                else:number=float(raw)
                require(math.isfinite(number),"Transpose Table requires finite values")
                matrix[index,j]=number
        require(len(row_map)==nr,"Transpose Table row count differs from source")
        # Public typed Numeric foundation tensor operation, no independent
        # transpose algorithm or local scientific calculation.
        numeric=self.host.modules["NUMERIC_API_v1"]
        operand={"kind":"array","shape":[nr,nc],"real":NumericArray(matrix.ravel(order="F"),[nr,nc])}
        empty={"kind":"empty"}
        result=numeric.invoke(self.host,"foundation",["tensor","transpose",operand,empty,empty,{"kind":"struct","fields":{}}])
        def result_array(value):
            if isinstance(value,NumericArray):
                require(list(value.shape)==[nc,nr],"Numeric transpose returned unexpected shape")
                return np.asarray(value.values,dtype=np.float64).reshape([nc,nr],order="F")
            require(nr==nc==1 and isinstance(value,(int,float)),"Numeric transpose returned unexpected scalar")
            return np.asarray([[value]],dtype=np.float64)
        real=result_array(result["value_real"])
        imaginary=result_array(result["value_imaginary"])
        require(np.isfinite(real).all() and not np.any(imaginary),"Numeric transpose returned invalid real values")
        # Type preservation, including sign of zero, is part of this structural
        # contract; independently validate the provider's ordered cells.
        for r in range(nc):
            for c in range(nr):
                require(struct.pack("d",real[r,c])==struct.pack("d",matrix[c,r]),"Numeric transpose changed a source value")
        self.schema=[self.field(row_id,"string"),self.field(label_out,"string")]
        for entry in row_map:
            identifier=entry["output_variable_id"];label=entry["source_row_label"]
            field=self.field(identifier,dtype,unit,"data")
            for k in representation:
                if k in base:field[k]=base[k]
            field["display_label"]=label if label else identifier
            field["semantic_reason"]="Transposed matrix column; consult row and column mapping"
            self.schema.append(field)
        row_descriptors=[]
        for j,spec in enumerate(specs):
            label=spec.get("display_label") or spec.get("name") or keys[j]
            row_descriptors.append(dict(output_row_ordinal=j,source_variable_id=keys[j],source_variable_label=label,dtype=dtype,unit=unit))
        self.options["transpose_source_rows"]=nr
        self.options["transpose_source_columns"]=nc
        self.options["transpose_output_rows"]=nc
        self.options["transpose_output_value_columns"]=nr
        self.options["transpose_column_map"]=row_map
        self.options["transpose_row_map"]=row_descriptors
        self.options["transpose_authority"]="NUMERIC_API_v1 foundation tensor transpose"
        self.options["transpose_order_policy"]="Output rows follow declared input value Variable IDs; output value columns follow original source row order"
        self.options["transpose_value_policy"]="Finite real homogeneous values only; exact binary64 admission for integers; original dtype and unit; no interpolation"
        # A variable is now a row, not an ordinary column-to-column mapping.
        # The two explicit maps describe cell lineage without false bindings.
        for j,descriptor in enumerate(row_descriptors):
            yield [descriptor["source_variable_id"],descriptor["source_variable_label"]]+[int(x) if integral else float(x) for x in real[j,:]]

    def transformed(self):
        if "transpose_table" in self.options:
            yield from self.transpose_table()
            return
        if self.op=="split_intervals":
            yield from self.split_intervals()
            return
        if "pivot_wide_long" in self.options:
            yield from self.pivot_wide_long()
            return
        if "pivot_long_wide" in self.options:
            yield from self.pivot_long_wide()
            return
        if "grouped_aggregation" in self.options:
            yield from self.grouped_aggregation()
            return
        if "group_rows" in self.options:
            yield from self.group_rows()
            return
        if "duplicate_rows" in self.options:
            yield from self.duplicate_rows()
            return
        if "missing_values" in self.options:
            yield from self.missing_values()
            return
        if "lag_lead" in self.options:
            yield from self.lag_lead()
            return
        if self.op == "smooth_curve":
            from dataset_transform_smoothing_v1 import rows
            yield from rows(self)
            return
        if self.op == "log_variables":
            from dataset_transform_log_v1 import rows
            yield from rows(self)
            return
        if self.op == "baseline_correct":
            from dataset_transform_baseline_v1 import rows
            yield from rows(self)
            return
        if self.op == "combine_selection":
            require(all(s.get("x_variable_id") and s.get("y_variable_id") for s in self.sources), "Selection members require explicit X/Y bindings")
            try:
                for source in self.sources[1:]: self.compatible(self.sources[0]["schema"],source["schema"])
                require(len({s["contract"] for s in self.sources})==1, "Source contracts differ")
                compatible = True
            except ValueError as conflict:
                compatible = False;self.compatibility_conflicts.append(str(conflict))
            if compatible:
                self.effective_op = "concat_rows"
                self.options["include_lineage"] = "1"
                self.options.setdefault("lineage_prefix", "selection_")
                self.op = "concat_rows"
                try: yield from self.transformed()
                finally: self.op = "combine_selection"
            else:
                self.effective_op = "curve_bundle"
                self.options["representation"] = "long"
                yield from self.bundle()
            return
        if self.op in ("curve_bundle", "build_family"):
            yield from self.bundle();return
        if self.op in ("merge_columns", "join_by_key"):
            if self.op == "join_by_key": self.options["mode"] = "exact_key"
            yield from self.merged();return
        self.schema = [dict(v) for v in self.sources[0]["schema"]]
        if len(self.sources) > 1:
            require(self.op in ("concat_rows", "reverse_rows", "reverse_range"), "Operation requires one source")
            for source in self.sources[1:]: self.compatible(self.schema, source["schema"])
            if self.op == "concat_rows" and self.output.get("contract", "auto") != "table.generic":
                require(len({str(s["contract"]) for s in self.sources}) == 1, "Concat contracts differ; explicitly request table.generic")
        reorder = self.sequence(self.option("reorder", ""))
        indices = list(range(len(self.schema)))
        if reorder:
            require(len(reorder) == len(self.schema) and set(reorder) == {v["variable_id"] for v in self.schema}, "Reorder must contain every output Variable ID exactly once")
            indices = [[v["variable_id"] for v in self.schema].index(v) for v in reorder]
            self.schema = [self.schema[i] for i in indices]
        family_indices = None
        if self.op == "split_family":
            member_variable = self.option("member_variable_id", "member_id")
            identifiers = [v["variable_id"] for v in self.schema]
            require(member_variable in identifiers, "Family member identity variable is absent")
            family_indices = identifiers.index(member_variable)
            outputs = self.dictionary(self.output.get("member_outputs", ""))
            members = set(self.sequence(self.option("members", ""))) or set(outputs)
            require(members, "Select explicit family members")
            require(members == set(outputs), "Every split member requires an explicit output Dataset ID")
        matrix = None
        if self.op == "transform_xy":
            matrix = [float(v) for v in self.sequence(self.option("matrix", ""))]
            require(len(matrix) == 6 and all(math.isfinite(v) for v in matrix), "Affine XY matrix requires six finite values {a b c d tx ty}")
            identifiers = [v["variable_id"] for v in self.schema]
            xi, yi = identifiers.index(self.option("x_variable_id")), identifiers.index(self.option("y_variable_id"))
            require(self.schema[xi]["dtype"] != "string" and self.schema[yi]["dtype"] != "string", "Affine coordinates must be numeric")
            require((matrix[1] == 0 and matrix[2] == 0) or self.schema[xi].get("unit", "") == self.schema[yi].get("unit", ""), "Mixed-axis affine transformation requires equal units or explicit conversion")
            self.schema[xi]["dtype"] = self.schema[yi]["dtype"] = "float64"
        include_lineage = str(self.option("include_lineage", "0")).lower() in ("1", "true", "yes")
        prefix = self.option("lineage_prefix", "selection_")
        if include_lineage:
            generated = [self.field(prefix+"member_id"), self.field(prefix+"source_dataset_id"), self.field(prefix+"source_sha256"), self.field(prefix+"source_row_ordinal", "int64"), self.field(prefix+"source_x_variable_id"), self.field(prefix+"source_y_variable_id")]
            require(not {v["variable_id"] for v in generated}.intersection(v["variable_id"] for v in self.schema), "Generated lineage columns collide; choose an explicit lineage_prefix")
            for spec in generated: self.host.call("::GX::datasetPublicationV2ValidateId", "variable", spec["variable_id"])
            self.schema.extend(generated)
        row_index = self.dictionary(self.option("row_index", ""))
        if row_index:
            require(self.op == "project_variables" and len(self.sources) == 1 and not include_lineage,
                    "row_index requires one complete source and no native lineage")
            index_id = row_index["variable_id"]
            base = int(row_index["base"])
            require(base in (0, 1), "row_index base must be 0 or 1")
            require(index_id not in {v["variable_id"] for v in self.schema}, "Generated row index Variable ID collides")
            self.host.call("::GX::datasetPublicationV2ValidateId", "variable", index_id)
            require(self.sources[0]["row_count"] - 1 + base <= 2**64 - 1, "row_index overflows uint64")
            self.schema.append(self.field(index_id, "uint64", "1"))
        for source in self.sources:
            geometry_gap = None
            if any("native_geometry" in s for s in self.sources):
                gap_identifier = prefix+"break_before"
                geometry_gap = [v["variable_id"] for v in source["schema"]].index(gap_identifier)
            first_output = True
            for record in self.source_rows(source):
                row = [record[2+i] for i in indices]
                if geometry_gap is not None:
                    output_gap = indices.index(geometry_gap)
                    reversed_source = str(source.get("reverse","0")).lower() in ("1","true","yes")
                    if first_output:
                        row[output_gap] = int(source is not self.sources[0])
                    elif reversed_source:
                        following = self.db.execute(f"SELECT c{geometry_gap} FROM {source['table']} WHERE seq=?",(record[0]+1,)).fetchone()
                        row[output_gap] = int(bool(following and following[0]))
                    first_output = False
                if family_indices is not None and str(row[family_indices]) not in members: continue
                if matrix is not None:
                    x, y = row[xi], row[yi];a,b,c,d,tx,ty = matrix
                    row[xi],row[yi] = a*x+b*y+tx,c*x+d*y+ty
                if include_lineage:
                    row += [source["member_id"],source["dataset_id"],source["sha256"],record[1],source.get("x_variable_id", ""),source.get("y_variable_id", "")]
                if row_index:
                    require(record[0] == record[1], "row_index requires original complete source order")
                    row.append(record[1] + base)
                yield row

    def output_rows(self):
        iterator=iter(self.transformed())
        first=next(iterator,None)
        if first is None: return
        polar=self.dictionary(self.option("polar_output",""))
        if not polar:
            yield first;yield from iterator;return
        require(set(polar).issubset({"representation","frame","x_variable_id","y_variable_id","theta_variable_id","radius_variable_id","angle_defined_variable_id"}),"Unknown polar output option")
        representation=polar.get("representation","both")
        require(representation in ("cartesian","polar","both"),"Polar output representation must be cartesian, polar or both")
        if representation=="cartesian":
            yield first;yield from iterator;return
        identifiers=[v["variable_id"] for v in self.schema]
        xi,yi=identifiers.index(polar["x_variable_id"]),identifiers.index(polar["y_variable_id"])
        require(xi!=yi and self.schema[xi].get("unit","")==self.schema[yi].get("unit",""),"Polar publication requires distinct X/Y with explicit matching units")
        require(self.schema[xi].get("unit",""),"Polar radius needs a declared working unit")
        frame=self.dictionary(polar.get("frame",""))
        theta_id=polar.get("theta_variable_id","theta");radius_id=polar.get("radius_variable_id","r");valid_id=polar.get("angle_defined_variable_id","theta_defined")
        require(len({theta_id,radius_id,valid_id})==3 and not {theta_id,radius_id,valid_id}.intersection(identifiers),"Polar output Variable IDs collide; choose explicit distinct names")
        kept=[i for i in range(len(identifiers)) if representation=="both" or i not in (xi,yi)]
        unit=self.schema[xi]["unit"]
        angle_unit="deg" if str(frame.get("degrees","0")).lower() in ("1","true","yes") else "rad"
        theta=self.field(theta_id,"float64",angle_unit,"coordinate");theta["display_label"]="Polar angle"
        radius=self.field(radius_id,"float64",unit,"data");radius["display_label"]="Polar radius"
        valid=self.field(valid_id,"bool");valid["display_label"]="Angle defined (false at origin)"
        self.schema=[self.schema[i] for i in kept]+[theta,radius,valid]
        pending=[first]
        while pending:
            pending.extend(itertools.islice(iterator,8192-len(pending)))
            # Canonical missing numeric cells arrive as None. Reject them
            # before conversion, with the same domain error as NaN and Inf.
            require(all(row[xi] is not None and row[yi] is not None for row in pending),
                    "Polar publication requires finite complete XY rows; select valid rows explicitly")
            coordinates=[(float(row[xi]),float(row[yi])) for row in pending]
            require(all(math.isfinite(x) and math.isfinite(y) for x,y in coordinates),"Polar publication requires finite complete XY rows; select valid rows explicitly")
            encoded=base64.b64encode(b"".join(struct.pack("<dd",x,y) for x,y in coordinates)).decode("ascii")
            result=self.dictionary(self.host.call("::GX::native2DGeometryPolarBulk",frame,encoded))
            values=list(struct.iter_unpack("<dd",base64.b64decode(result["theta_r_base64"],validate=True)))
            defined=base64.b64decode(result["angle_defined_base64"],validate=True)
            require(len(values)==len(pending)==len(defined),"Native polar result shape differs")
            for row,(theta_value,radius_value),flag in zip(pending,values,defined): yield [row[i] for i in kept]+[theta_value,radius_value,int(flag)]
            self.options["polar_scientific_policy"]={key:result[key] for key in ("frame","policy","origin_angle_policy","normalization")}
            pending=list(itertools.islice(iterator,1))

    def run(self):
        try:
            self.load()
            count = 0
            split_outputs = self.dictionary(self.output.get("member_outputs", "")) if self.op in ("split_family","split_intervals") else {}
            split_indices = {member:index for index,member in enumerate(split_outputs)}
            with (self.directory / "values.hexrows").open("w", encoding="ascii") as out:
                for row in self.output_rows():
                    encoded = []
                    for value, spec in zip(row, self.schema):
                        if value is None: value = "" if spec["dtype"] == "string" else "NaN"
                        if isinstance(value, float): value = format(value, ".17g")
                        encoded.append(str(value).encode("utf-8").hex())
                    line = "\t".join(encoded) + "\n"
                    out.write(line);count += 1
                    if split_outputs:
                        if self.op=="split_intervals":
                            member=self.split_member
                        else:
                            member_column = [v["variable_id"] for v in self.schema].index(self.option("member_variable_id", "member_id"))
                            member = str(row[member_column])
                        if member not in self.part_handles:
                            if len(self.part_handles) >= 32:
                                _, handle = self.part_handles.popitem(last=False);handle.close()
                            self.part_handles[member] = (self.directory / f"part_{split_indices[member]:06d}.hexrows").open("a", encoding="ascii")
                        self.part_handles[member].write(line)
                        self.part_handles.move_to_end(member)
                        self.family_parts[member] = self.family_parts.get(member,0)+1
            require(count > 0, "Transform selects no output rows")
            require(not split_outputs or set(self.family_parts) == set(split_outputs), "Requested split family member is absent")
            names = [s["variable_id"] for s in self.schema]
            require(len(set(names)) == len(names), "Output Variable IDs collide")
            contract = self.output.get("contract", "auto")
            if contract == "auto":
                contract = "table.generic" if self.op in ("extract_family_member", "split_family") else "curve_family.table" if self.effective_op in ("curve_bundle", "build_family") and self.option("representation", "long") != "wide" else self.sources[0]["contract"] if len(self.sources) == 1 else "table.generic"
            allowed = {"variable_id", "name", "canonical", "display_label", "dtype", "rank", "dimension_ids", "coordinate_variable_ids", "coordinate_role", "axis_kind", "unit", "semantic_role", "value_kind", "semantic_source", "semantic_reason", "value_format", "decimal_separator", "canonical_unit", "to_canonical", "from_canonical", "time_origin", "time_reference", "instrument_id", "instrument_channel"}
            if self.op in ("project_variables", "rename_reorder", "split_intervals") or "missing_values" in self.options or "duplicate_rows" in self.options:
                for variable in self.schema:
                    if variable.get("coordinate_variable_ids"):
                        variable["coordinate_variable_ids"] = ";".join(related for related in variable["coordinate_variable_ids"].split(";") if related in names)
                self.options["coordinate_reference_policy"] = "Preserve selected coordinate references under explicit ID maps; omit references to excluded output Variables without adding columns."
            self.schema = [{k:v for k,v in variable.items() if k in allowed} for variable in self.schema]
            for variable in self.schema: variable.update(shape=str(count), maxshape="*", axis_count=str(count))
            mapping = []
            for source in self.sources:
                if "pivot_wide_long" in self.options or "transpose_table" in self.options:
                    pairs = []  # Explicit reshaping provenance, not ordinary column bindings.
                elif self.effective_op in ("curve_bundle", "build_family"):
                    pairs = [(source["x_variable_id"], "x"), (source["y_variable_id"], f"y_{source['member_id']}" if self.option("representation", "long") == "wide" else "y")]
                else:
                    pairs = [(identifier,spec["variable_id"]) for identifier,spec in zip(source["selected_variable_ids"],source["schema"])]
                for identifier, output in pairs:
                    if output not in names: continue
                    mapping.append({"source_dataset_id": source["dataset_id"], "source_variable_id": identifier, "member_id": source["member_id"], "output_variable_id": output})
                if self.effective_op in ("curve_bundle", "build_family") or (self.op=="combine_selection" and source.get("x_variable_id")):
                    descriptor = {"member_id": source["member_id"], "source_dataset_id": source["dataset_id"], "source_sha256": source["sha256"], "row_count": source["row_count"]}
                    for axis in ("x", "y"):
                        identifier = source[f"{axis}_variable_id"]
                        index = source["selected_variable_ids"].index(identifier)
                        descriptor[f"bundle_{axis}_variable_id"] = source["schema"][index]["variable_id"] if self.effective_op=="concat_rows" else "x" if axis=="x" else f"y_{source['member_id']}" if self.option("representation", "long") == "wide" else "y"
                        descriptor[f"{axis}_variable_id"] = identifier
                        descriptor[f"{axis}_descriptor"] = {k:v for k,v in source["schema"][index].items() if k in allowed}
                    self.member_descriptors.append(descriptor)
            report = {"api_version": 1, "operation": self.op, "effective_operation": self.effective_op, "effective_options": self.options, "compatibility_conflicts": self.compatibility_conflicts, "member_variable_id": self.option("lineage_prefix", "selection_")+"member_id" if self.effective_op=="concat_rows" and self.op=="combine_selection" else "member_id", "row_count": count,
                      "variables": self.schema, "contract": contract,
                      "source_fingerprints": [{"dataset_id": s["dataset_id"], "member_id": s["member_id"], "sha256": s["sha256"], "variable_ids": s["selected_variable_ids"], "row_count": s["row_count"]} for s in self.sources],
                      "conversions": self.conversions, "calibrations": self.calibrations, "unit_assumptions": self.unit_assumptions, "family_coordinates": self.family_coordinates, "family_parts": self.family_parts, "variable_mapping": mapping + self.bundle_auxiliary_mapping, "member_descriptors": self.member_descriptors,
                      "ordering": self.options["transpose_order_policy"] if "transpose_table" in self.options else self.options["split_order_policy"] if self.op=="split_intervals" else self.options["unpivot_order_policy"] if "pivot_wide_long" in self.options else self.options["pivot_order_policy"] if "pivot_long_wide" in self.options else self.options["aggregation_order_policy"] if "grouped_aggregation" in self.options else self.options["group_rows_order_policy"] if "group_rows" in self.options else "explicit stable tuple sort; ties retain original row order" if self.op == "sort_rows" else "explicit source/member order; original row order unless reverse operation",
                      "interpolation": "none", "max_input_chunk_rows": self.max_input_chunk, "input_chunk_limit": 65536, "input_chunks": self.input_chunks, "binary_columns_returned": self.binary_columns, "sqlite_cache_bytes": 4194304}
            if hasattr(self, 'smoothing_receipt'):
                report['smoothing_receipt'] = self.smoothing_receipt
            if hasattr(self, 'baseline_receipt'):
                report['baseline_receipt'] = self.baseline_receipt
            if hasattr(self, 'logarithm_receipt'):
                report['logarithm_receipt'] = self.logarithm_receipt
            print(self.host.tcl.call("format", "%s", self.host.tcl_arg(report)))
        finally:
            try:
                if self.input_access is not None:
                    self.host.call("::GX::datasetAccessClose", self.input_access)
            finally:
                for handle in self.part_handles.values(): handle.close()
                self.db.close();self.host.cleanup()


if __name__ == "__main__":
    try:
        require(len(sys.argv) == 4, "usage: dataset_transform_worker_v1.py RUNTIME REQUEST PRIVATE_DIRECTORY")
        Transform(*sys.argv[1:]).run()
    except Exception as exc:
        print(f"Dataset Transform: {exc}", file=sys.stderr)
        sys.exit(1)
