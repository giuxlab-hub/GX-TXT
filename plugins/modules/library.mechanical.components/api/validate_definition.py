# SPDX-License-Identifier: GPL-3.0-only
import importlib.util
from pathlib import Path

framework = Path(__file__).resolve().parents[2]
path = framework / 'contract.mechanical_component/api/schema.py'
spec = importlib.util.spec_from_file_location('mechanical_dataset_schema', path)
schema = importlib.util.module_from_spec(spec)
spec.loader.exec_module(schema)
validate_entry = schema.validate_entry
