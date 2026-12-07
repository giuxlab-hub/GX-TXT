"""Read an original registered Fourier Study publication for first Function admission."""
# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import contextlib
from hashlib import sha256
import json
from pathlib import Path
import re

import numpy as np

from gxtxt_job_supervisor import _admission_scope, connect, status
from gxtxt_script_bridge_server import NumericArray


STUDY_SHA256 = 'c5e4ec6b593a14c6bc94216ae2df2e269435d6e944b99f73668bb850cc03b1a9'
REFERENCE = 'session:math_fourier_study_' + STUDY_SHA256[:24]
HEX = re.compile(r'[a-f0-9]{64}')
JOB = re.compile(r'script-[A-Za-z0-9-]{1,120}')


def _require(condition, reason):
    if not condition:
        raise ValueError(reason)


def _encoded(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':'), allow_nan=False).encode()


def _unique(pairs):
    value = dict(pairs)
    _require(len(value) == len(pairs), 'Duplicate field in the Fourier Study record.')
    return value


def _request(host, job_id, dataset_id):
    """The Study used a registered Script Job and its original publication request."""
    _require(isinstance(job_id, str) and JOB.fullmatch(job_id), 'Select a Fourier publication Job.')
    root = Path(str(host.call('::GX::scriptJobRoot')))
    scope = _admission_scope(root)
    with contextlib.closing(connect(root, existing_only=True, expected_scope=scope, initialize=False)) as db:
        row = db.execute("SELECT * FROM jobs WHERE id=? AND state='COMPLETED'", (job_id,)).fetchone()
        _require(row is not None, 'The original successful Fourier publication Job is unavailable in this installation.')
        job = status(row)
    _require(scope == _admission_scope(root) and job.get('lease_observer', {}).get('job_root') == scope,
             'The original Fourier publication Supervisor journal changed.')
    _require(job.get('id') == job_id == job.get('run_id') and job.get('session') == str(host.session)
             and job.get('job_root') == str(root) and job.get('origin') == 'user_script'
             and job.get('language') == 'Python' and job.get('source_sha256') == STUDY_SHA256
             and job.get('reference') == REFERENCE and job.get('debug') in (False, 0, '0')
             and job.get('exit_code') == 0 and job.get('publication_recovery') == 'PASS'
             and job.get('published_datasets') == [dataset_id],
             'Select the completed registered Fourier Study Job that published this Dataset in the current Session.')
    _require(job.get('source_owner_context') == str(host.call('::GX::scriptRegistryOwnerContext','session',host.session))
             and HEX.fullmatch(job.get('source_record_sha256', '')),
             'The Fourier Study registration belongs to a different physical Session Registry.')
    raw = job.get('parameters', {}).get('study_request')
    _require(isinstance(raw,str) and 1 <= len(raw) <= 65536, 'The original Fourier publication request is unavailable.')
    request = json.loads(base64.b64decode(raw,validate=True),object_pairs_hook=_unique)
    _require(request.get('action') == 'publish' and request.get('output_id') == dataset_id
             and HEX.fullmatch(request.get('source_revision','')),
             'The selected Job did not publish this reviewed Fourier reconstruction.')
    return request


def _identity(host, dataset_id):
    row = host.as_dict(host.call('::GX::curveSourceDatasetIdentity',host.session,dataset_id))
    result = {key:str(row[key]) for key in ('dataset_id','sha256','schema_identity')}
    _require(result['dataset_id'] == dataset_id and HEX.fullmatch(result['sha256'])
             and HEX.fullmatch(result['schema_identity']), 'The Dataset lacks a checked scientific identity.')
    return result


def _revisions(host, source_id, output_id):
    return [(name, str(host.tcl.call('format','%s',host.call('::GX::datasetRevisionToken',name,host.session))))
            for name in (source_id,output_id)]


def _column(value, rows):
    _require(isinstance(value,NumericArray) and value.dtype == 'float64' and
             tuple(value.shape) in ((rows,1),(1,rows),(rows,)), 'Expected a complete binary64 reconstruction column.')
    result = np.asarray(value.values).reshape(-1)
    _require(result.size == rows and np.isfinite(result).all(), 'Invalid Fourier reconstruction samples.')
    return result


def _equal(left, right):
    return left.shape == right.shape and left.dtype == right.dtype and left.tobytes() == right.tobytes()


def _verify_grid(host, p, record, dataset_id):
    """Verify the actual scientific columns against the model bound by the original Job."""
    n, retained, count = p['fit_order'],p['retained_order'],p['display_points']
    _require(type(n) is int and 1 <= n <= 32 and type(retained) is int and 0 <= retained <= n
             and type(count) is int and 129 <= count <= 4096 and count == int(record['row_count']),
             'The published Fourier Study has invalid harmonic orders or display dimensions.')
    orders = {'fitted':n, 'partial':retained}
    for member in p.get('order_sweep', []):
        k, name = member['order'], member['variable_id']
        _require(type(k) is int and 0 <= k <= n and
                 name == ('partial' if k == retained else 'fitted' if k == n else f'partial_{k}'),
                 'The published Fourier truncation does not match its scientific column.')
        orders[name] = k
    columns = ['time', *orders]
    _require(str(record['columns']).split(';') == columns and int(record['var_count']) == len(columns),
             'The published reconstruction columns differ from the authenticated fit.')
    # Compare the scientific schema emitted by the registered Study writer, including
    # calibration defaults. Equal binary64 values alone do not establish equal coordinates.
    schema = host.as_list(host.call('::GX::datasetVariableSchemaV3', dataset_id))
    _require(len(schema) == len(columns), 'The reconstruction variable schema changed.')
    time_axis = p['source']['time_axis']
    values = {}
    for position, (name, descriptor) in enumerate(zip(columns, schema), 1):
        coordinate = name == 'time'
        expected = dict(variable_id=name, enabled='1', source_column='', source_channel='',
                        original_header=name, canonical=name, canonical_position=str(position),
                        dtype='float64', rank='1', dimension_ids='sample', shape=str(count),
                        coordinate_variable_ids='' if coordinate else 'time',
                        coordinate_role='coordinate' if coordinate else 'data',
                        axis_kind='explicit', axis_origin='', axis_step='', axis_count=str(count),
                        component_ids='', group_id='', value_kind='number', value_format='',
                        decimal_separator='.', unit=p['time_unit'] if coordinate else p['response_unit'],
                        canonical_unit='', to_canonical='', from_canonical='',
                        semantic_role=time_axis.get('semantic_role','generic') if coordinate else 'generic',
                        semantic_source='plugin', instrument_id='', instrument_channel='',
                        time_reference=time_axis.get('time_reference','elapsed') if coordinate else 'elapsed',
                        time_origin=time_axis.get('time_origin','') if coordinate else '')
        # The Curve Source identity excludes these three descriptive fields.
        scientific = {k: str(host.tcl.call('format','%s',value))
                      for k,value in host.as_dict(descriptor).items()
                      if k not in ('display_label','description','semantic_reason')}
        _require(scientific == expected,
                 f'The scientific variable schema of Fourier reconstruction column {name} changed.')
        block = host.invoke_registered('CANONICAL_DATASET_API_v2', 'read_hyperslab',
                                       [dataset_id, name, [0], [count]])
        values[name] = _column(block['values'],count)
    time = np.linspace(*p['display_bounds'],count)
    _require(_equal(values['time'],time), 'The canonical display coordinates differ from the registered Fourier Study.')
    coefficients = np.array(p['coefficients'],dtype=np.float64)
    _require(coefficients.shape == (2*n+1,) and np.isfinite(coefficients).all(),
             'The reviewed harmonic coefficient vector is incomplete.')
    model = dict(model='fourier',parametric=False,order=n,origin=p['origin_time'],period=p['period'],
                 fundamental_angular_frequency=p['fundamental_angular_frequency'],
                 coefficients=NumericArray(coefficients,[len(coefficients),1]))
    query = NumericArray(time,[count,1])
    expected = {}
    for name,k in orders.items():
        if k not in expected:
            subset = model
            if k < n:
                selected = coefficients.copy()
                selected[2*k+1:] = 0.0
                subset = host.invoke_registered('NUMERIC_API_v1','curve_model_parameter_state',
                                                [model,NumericArray(selected,[len(selected),1])])['model']
            evaluated = host.invoke_registered('NUMERIC_API_v1','curve_model_evaluate',[subset,query])
            _require(_equal(time,_column(evaluated['x'],count)), 'The Fourier evaluator changed the query coordinates.')
            expected[k] = _column(evaluated['y'],count)
        _require(_equal(expected[k],values[name]), f'Canonical column {name} differs from the admitted Fourier fit.')


def _capture(host, job_id, dataset_id):
    request = _request(host,job_id,dataset_id)
    source_id = request['dataset_id']
    _require(source_id != dataset_id, 'The measurement and reconstruction require distinct Dataset identities.')
    revisions = _revisions(host,source_id,dataset_id)
    record = host.as_dict(host.call('::GX::sessionInspectionDataset',dataset_id,host.session))
    _require(str(record['contract']) == 'table.generic' and str(record['storage_provider']) == 'hdf5'
             and str(record['producer_module']) == 'analysis.python_script'
             and str(record['source_dataset_ids']) == source_id
             and str(record['source_variable_ids']).split(';') == [request['x_variable_id'],request['y_variable_id']],
             'The selected Dataset differs from the registered Fourier publication and its source variables.')
    raw = str(record['provenance'])
    _require(1 <= len(raw.encode()) <= 262144, 'Invalid Fourier Study provenance size.')
    p = json.loads(raw,object_pairs_hook=_unique)
    revision = request['source_revision']
    _require(p.pop('review_sha256',None) == revision and sha256(_encoded(p)).hexdigest() == revision,
             'The canonical Fourier characterization differs from the original admitted publication request.')
    _require(p['study'] == 'finite_sample_fourier_v1' and all(p['source'][key] == request[key]
             for key in ('dataset_id','x_variable_id','y_variable_id')),
             'The reviewed Fourier Study belongs to a different source.')
    _require(_identity(host,source_id) == p['source']['identity'], 'The original Fourier measurements or scientific schema changed.')
    output = _identity(host,dataset_id)
    _verify_grid(host,p,record,dataset_id)
    _require(revisions == _revisions(host,source_id,dataset_id) and _identity(host,dataset_id) == output
             and _identity(host,source_id) == p['source']['identity'] and _request(host,job_id,dataset_id) == request,
             'The source, reconstruction or original Job changed during scientific verification.')
    pub = dict(job_id=job_id,worker_sha256=STUDY_SHA256,dataset_id=dataset_id,dataset_sha256=output['sha256'],
               dataset_schema_identity=output['schema_identity'],review_sha256=revision)
    return p, pub, revisions


def capture(host, job_id, dataset_id):
    """First construction uses only the original publish Job and canonical reconstruction ID."""
    p, pub, _ = _capture(host,job_id,dataset_id)
    return p, pub


def verify_current(host, characterization, publication):
    """Recheck a fresh public write and return the two canonical revisions for its atomic commit."""
    p, pub, revisions = _capture(host,publication['job_id'],publication['dataset_id'])
    _require(_encoded(p) == _encoded(characterization) and pub == publication,
             'The Function source differs from the authentic current Fourier publication.')
    return revisions
