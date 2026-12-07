"""Bounded display of an admitted Curve Fitter Function, without new inference."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import json
from notation_compiler_v1 import Compiler


def expression_view(source):
    """Recreate the exact AST exhibition view used by the original serializer."""
    view = deepcopy(source)
    definition = view['definition']
    if definition.get('kind') != 'retained_numeric_model' or 'retained_model' not in definition:
        raise ValueError('Accepted fit requires its original retained Numeric model')
    definition['kind'] = 'expression_ast'
    del definition['retained_model']
    return view


def inspection(source, identities, codec, framework):
    """Expose stored physical axes, fitted basis and qualified domains only."""
    formatter = Compiler(codec, framework)
    scalar = lambda value: formatter._scalar_text(value)[1]
    symbols = {s['id']: s for s in source['symbols']}
    if len(symbols) != len(source['symbols']):
        raise ValueError('Accepted fit Symbol identities must be unique')
    def row(label, value, anchor=None):
        if type(label) is not str or type(value) is not str or len((label + value).encode('utf-8')) > 16384:
            raise ValueError('Accepted fit inspection row exceeds its bounded profile')
        result = dict(label=label, value=value)
        if anchor is not None: result['source_anchor'] = deepcopy(anchor)
        return result
    def section(title, rows): return dict(title=title, rows=rows)
    def unit(symbol):
        ref = symbol['type']['unit']
        if ref['registry_context_sha256'] != source['unit_context']['fingerprint_sha256']:
            raise ValueError('Accepted fit Unit differs from its admitted context')
        return ref['unit_id']
    axes = []
    for symbol in source['symbols']:
        if symbol['role'] in ('free_input', 'output'):
            axes.append(row(symbol['role'].replace('_',' ').capitalize(), symbol['label']+' ['+symbol['id']+'] · '+unit(symbol),
                            dict(kind='symbol', symbol_id=symbol['id'])))
    parameters, values = [], []
    for p in source['parameters']:
        symbol = symbols[p['symbol_id']]; value = p['value']; component = value['component']
        if value['kind'] != 'scalar' or component['unit_ref'] != dict(symbol_id=p['symbol_id'],logical_flat_index=0):
            raise ValueError('Accepted fit coefficient differs from its source Unit binding')
        anchor = dict(kind='parameter_component',symbol_id=p['symbol_id'],component_id=component['component_id'])
        exact = scalar(value['value']); uid = unit(symbol)
        values.append(row(symbol['label']+' ['+p['symbol_id']+']',exact+' · '+uid+' · '+p['declaration_role'],anchor))
        covariance = component['covariance_binding']
        values.append(row('Uncertainty',covariance['kind'].replace('_',' ')+': '+covariance.get('reason',''),anchor))
        parameters.append(dict(symbol_id=p['symbol_id'],component_id=component['component_id'],scalar=deepcopy(value['value']),
                               exact_text=exact,unit_id=uid,source_target=deepcopy(anchor)))
    constants=[]
    for entry in source['constants']:
        symbol=symbols[entry['symbol_id']];assignment=symbol['declared_assignment']
        if assignment['kind'] != 'scalar': raise ValueError('Accepted fit normalization requires scalar values')
        constants.append(row(symbol['label']+' ['+symbol['id']+']',scalar(assignment['value'])+' · '+unit(symbol),
                             dict(kind='constant',symbol_id=symbol['id'])))
    domains=[]
    for key,title in (('training','Training observations'),('admitted_evaluation','Admitted evaluation'),('definition','Definition')):
        domain=source['domains'][key]; anchor=dict(kind='metadata',section='domains',pointer='/'+key)
        if domain['status'] != 'available':
            domains.append(section(title,[row('Coverage',domain['status']+': '+domain['reason'],anchor)]));continue
        entries=[]
        for region in domain['representation']['regions']:
            for interval in region['intervals']:
                lo=interval['lower'];hi=interval['upper'];symbol=symbols[interval['symbol_id']]
                if lo['kind']!='finite' or hi['kind']!='finite': raise ValueError('Accepted fit domain requires finite original bounds')
                text=('[' if interval['lower_closed'] else '(')+scalar(lo['value'])+', '+scalar(hi['value'])+(']' if interval['upper_closed'] else ')')
                entries.append(row(symbol['label'],text+' · '+unit(symbol),dict(kind='domain',domain_id=domain['domain_id'])))
        entries.append(row('Qualification',domain['coverage']['qualified_statement'],anchor))
        domains.append(section(title,entries))
    sections=[section('Physical axes',axes),section('Fitted coefficients in recorded evaluation basis',values),
              section('Coordinate translation and normalization',constants),*domains,
              section('Scientific status',[row('Model',source['metadata']['description']),row('Inference',source['inference']['reason'])])]
    provenance=[section('Origin',[row('Title',source['metadata']['title']),row('Producer',source['provenance']['producer_id']),
                                  row('Source',source['provenance']['origin']['statement'])])]
    result=dict(schema='gxtxt.function_inspection_presentation.v1',source_identities=deepcopy(identities),sections=sections,
                provenance_sections=provenance,parameter_values=parameters,mathematical_admission=False)
    if len(json.dumps(result,ensure_ascii=False).encode('utf-8')) > 1048576:
        raise ValueError('Accepted fit inspection exceeds its bounded profile')
    return result
