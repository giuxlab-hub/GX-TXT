"""Readable projection of an admitted fitted Fourier Function for the native Viewer."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import struct

from retained_fourier_function_v1 import stored_characterization


def inspection(source, identities):
    fit, publication, retained = stored_characterization(source)
    x_unit, y_unit = fit['time_unit'], fit['response_unit']

    def row(label, value, anchor=None):
        result = dict(label=label, value=str(value))
        if anchor is not None:
            result['source_anchor'] = deepcopy(anchor)
        return result

    def section(title, *rows):
        return dict(title=title, rows=list(rows))

    def bounds(key):
        lo, hi = fit[key]
        return f'[{lo!r}, {hi!r}] {x_unit}'

    original = fit['source']
    observed = original['identity']
    sections = [
        section('Measured source and fitted model',
            row('Source Dataset', original['dataset_id']),
            row('Time variable', original['x_variable_id']+' ('+x_unit+')'),
            row('Response variable', original['y_variable_id']+' ('+y_unit+')'),
            row('Original observations', fit['rows']),
            row('Fit solver', fit['solver']),
            row('Observed interval', bounds('observation_bounds')),
            row('Admitted reconstruction interval', bounds('display_bounds')),
            row('Phase origin', f"{fit['origin_time']!r} {x_unit}"),
            row('Period', f"{fit['period']!r} {x_unit}"),
            row('Angular frequency', f"{fit['fundamental_angular_frequency']!r} rad per {x_unit}"),
            row('Fitted harmonics', fit['fit_order']), row('Retained harmonics', retained)),
    ]
    coefficient_rows, parameters = [], []
    for parameter in source['parameters']:
        key = parameter['symbol_id']
        current = parameter['value']
        if current['kind'] == 'scalar':
            components = ((current['value'],current['component']),)
        elif current['kind'] == 'indexed_dense':
            components = zip(current['storage']['values_row_major'], current['components_row_major'], strict=True)
        else:
            raise ValueError('Unsupported Fourier coefficient representation.')
        for typed, component in components:
            if typed['kind'] != 'binary64':
                raise ValueError('Expected an original stored binary64 Fourier coefficient.')
            value, = struct.unpack('>d',bytes.fromhex(typed['bits']))
            label = component['component_id']
            target = dict(kind='parameter_component',symbol_id=key,component_id=label)
            coefficient_rows.append(row(label,f'{value!r} {y_unit}',target))
            parameters.append(dict(symbol_id=key, component_id=label, scalar=deepcopy(typed),
                exact_text=repr(value), unit_id=y_unit, source_target=target))
    sections.append(section('Complete fitted coefficient table',*coefficient_rows))
    sections.append(section('Scientific qualifications',row('Interpretation',source['metadata']['description']),
                            row('Fit origin',source['scientific_status']['origin']['statement'])))
    provenance = [
        section('Original scientific publication',
            row('Supervisor Job',publication['job_id']),row('Study worker SHA-256',publication['worker_sha256']),
            row('Reviewed characterization SHA-256',publication['review_sha256']),
            row('Reconstruction Dataset',publication['dataset_id']),
            row('Reconstruction payload SHA-256',publication['dataset_sha256']),
            row('Reconstruction schema identity',publication['dataset_schema_identity'])),
        section('Measured observations',
            row('Original Dataset',original['dataset_id']),row('Original payload SHA-256',observed['sha256']),
            row('Original schema identity',observed['schema_identity']),
            row('Ordered observation SHA-256',fit['observations_sha256_le_binary64'])),
    ]
    return dict(schema='gxtxt.function_inspection_presentation.v1',source_identities=deepcopy(identities),
        sections=sections, provenance_sections=provenance, parameter_values=parameters, mathematical_admission=False)
