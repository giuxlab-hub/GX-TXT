"""Publish the exact Function selected in Mathematics Explorer through its original writer."""
# SPDX-License-Identifier: GPL-3.0-or-later
import json
import os
import re
from pathlib import Path

import numpy as np
import gxtxt

from gxtxt_job_supervisor import selected_algebra_job
from gxtxt_script_inspection import read_algebra_carrier


def checked_selection(text):
    def unique(pairs):
        fields = dict(pairs)
        if len(fields) != len(pairs):
            raise ValueError('Duplicate Algebra publication field')
        return fields

    if not isinstance(text, str) or not 1 <= len(text.encode('utf-8')) <= 8192:
        raise ValueError('Invalid Algebra publication request length')
    fields = json.loads(text, object_pairs_hook=unique)
    if (not isinstance(fields, dict) or
            set(fields) != {'schema', 'run_id', 'request_id', 'carrier_sha256', 'dataset_id', 'label'} or
            not all(isinstance(value, str) for value in fields.values()) or
            fields['schema'] != 'gxtxt.mathematics.publish-selected-result.v1' or
            not re.fullmatch(r'script-[A-Za-z0-9-]{1,120}', fields['run_id']) or
            not re.fullmatch(r'[A-Za-z0-9_-]{1,128}', fields['request_id']) or
            not re.fullmatch(r'[0-9a-f]{64}', fields['carrier_sha256']) or
            not re.fullmatch(r'[A-Za-z0-9_.-]{1,128}', fields['dataset_id']) or fields['dataset_id'] in {'.', '..'} or
            not 1 <= len(fields['label']) <= 256 or not fields['label'].strip() or
            any(ord(char) < 32 or ord(char) == 127 for char in fields['label'])):
        raise ValueError('Choose a completed result, a new Dataset ID and a single-line label')
    return fields


def main():
    context = gxtxt.gxtxt_context()
    request = checked_selection(context['parameters']['request'])
    directory = Path(context['output_dir'])
    if (directory.name != context['run_id'] or directory.name != os.environ['GXTXT_JOB_ID'] or
            directory.parent.name != 'scripts' or directory.parent.parent.name != 'analysis'):
        raise ValueError('The publication Job output differs from its Session execution')
    session = directory.parents[2]
    record = selected_algebra_job(Path(os.environ['GXTXT_JOB_ROOT']), session, request['run_id'], request['request_id'])
    proof, raw = read_algebra_carrier(session, request['run_id'], request['request_id'],
                                      request['carrier_sha256'], record=record, action='apply')
    operation = proof['operation']
    if request['dataset_id'] in operation['operand_datasets']:
        raise ValueError('Choose a new Dataset distinct from both operands')
    carrier = np.frombuffer(raw, dtype=np.uint8).reshape((-1, 1))
    options = {'dataset_id': request['dataset_id'], 'label': request['label']}
    gxtxt.gxtxt_api_call('MATHEMATICAL_MODEL_PROVIDER_API_v1', 'publish_function',
                         [operation['provider_id'], carrier, options])


if __name__ == '__main__':
    main()
