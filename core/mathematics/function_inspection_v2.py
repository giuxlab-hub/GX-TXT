"""Readable inspection of retained Functions and their canonical Algebra operands.

This presentation component resolves the source's original retained references;
it grants no Unit, mathematical, execution, Dataset or publication authority.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import json
# Version 1 remains byte-pinned by historical Function read contracts.
from pathlib import Path

from ordered_scalar_v1 import OrderedRealContext
from retained_state_transport_v1 import RetainedState, SCHEMA, TARGET
from schema_dispatch_v1 import SchemaCatalog, SchemaDocument, OperatorBinding


def exact_text(value, order):
    fraction=order.value(value)
    if value.get('kind') in ('binary32','binary64') and value['bits'] in ('80000000','8000000000000000'):
        return '-0'
    return str(fraction.numerator) if fraction.denominator==1 else str(fraction.numerator)+'/'+str(fraction.denominator)


def _state(source,codec,framework):
    installed=codec.decode((framework/'core/mathematics/runtime/catalog.json').read_bytes())
    documents=[]
    for row in installed['schemas']:
        relative=Path(row['path'])
        if relative.is_absolute() or '..' in relative.parts:raise ValueError('Invalid installed inspection schema path')
        documents.append(SchemaDocument(row['schema_id'],row['sha256'],(framework/relative).read_bytes()))
    catalog=SchemaCatalog(codec,tuple(documents),tuple(OperatorBinding(
        row['operator_id'],row['schema_id'],row['schema_sha256']) for row in installed['operators']))
    pins={r['schema_id']:r['sha256'] for r in installed['schemas']}
    value=json.dumps(source['definition']['retained_model'],ensure_ascii=False,separators=(',',':'),allow_nan=False).encode()
    return RetainedState(codec,catalog,value,pins[SCHEMA],pins[TARGET])


def inspection(source,identities,codec,framework):
    """Called after same-source C03 projection/layout checks, outside Tk."""
    if source.get('notation',{}).get('serializer',{}).get('id')=='gxtxt.ast-function.notation.v1':
        from ast_function_inspection_v1 import inspection as ast_inspection
        return ast_inspection(source,identities,codec,framework)
    framework=Path(framework)
    if (source.get('schema')!='gxtxt.mathematical.function.proposal.v4' or
        source.get('provider',{}).get('provider_id')!='polynomial.scaled_binary64_v1'):
        raise ValueError('Unsupported Function inspection source')
    state=_state(source,codec,framework)
    order=OrderedRealContext()
    symbols={r['id']:r for r in source['symbols']}
    units={r['unit_id']:r['original_definition'] for r in source['unit_context']['definitions']}
    sections=[];provenance=[];parameters=[]

    def unit_text(unit):
        if unit['registry_context_sha256']!=source['unit_context']['fingerprint_sha256'] or unit['unit_id'] not in units:
            raise ValueError('Inspection Unit differs from its admitted original context')
        identity=unit['unit_id'];label=units[identity]['label']
        return label+' ('+identity+')' if label and label!=identity else identity

    def row(label,value,anchor=None):
        if type(label) is not str or type(value) is not str or len((label+value).encode())>16384:
            raise ValueError('Inspection row exceeds its bounded text profile')
        result=dict(label=label,value=value)
        if anchor is not None:result['source_anchor']=anchor
        return result

    def section(title,rows,target=sections):
        target.append(dict(title=title,rows=rows))

    roles={'free_input':'Independent input','output':'Output','parameter':'Parameter'}
    section('Symbols and Units',[row(s['label'],roles.get(s['role'],s['role'])+' · '+unit_text(s['type']['unit']),
        dict(kind='symbol',symbol_id=s['id'])) for s in source['symbols']])
    values=[]
    for parameter in source['parameters']:
        identity=parameter['symbol_id'];symbol=symbols[identity];value=parameter['value']
        if value['kind']!='scalar_retained' or value['reference']['kind']!='numeric_element':
            raise ValueError('Parameter value has no supported exact retained inspection')
        reference=value['reference'];contained=reference['source']
        target=dict(kind='retained_state',state_projection_sha256=contained['state_projection_sha256'],
            value_path=contained['value_path'],selection=dict(kind='numeric_element',block_id=contained['block_id'],
                logical_flat_index=reference['logical_flat_index']))
        scalar=state.select(target).finite_scalar()
        component=value['component']
        if (component['component_id']!=identity or component['unit_ref']!={'symbol_id':identity,'logical_flat_index':0}):
            raise ValueError('Current Parameter component or Unit binding differs from its Symbol')
        text=exact_text(scalar,order)
        role={'fixed':'Fixed'}.get(parameter['declaration_role'],parameter['declaration_role'])
        values.append(row(symbol['label'],text+' · '+unit_text(symbol['type']['unit'])+' · '+role,target))
        covariance=component['covariance_binding']
        if covariance.get('kind')=='not_applicable':
            values.append(row(symbol['label']+' uncertainty','Not applicable: '+covariance['reason'],
                dict(kind='parameter_component',symbol_id=identity,component_id=component['component_id'])))
        parameters.append(dict(symbol_id=identity,component_id=component['component_id'],scalar=scalar,
            exact_text=text,unit_id=symbol['type']['unit']['unit_id'],source_target=target))
    section('Current fixed parameters',values or [row('Parameters','No Parameters declared')])
    # This admitted profile explicitly has no Constants. Do not turn a future
    # unsupported Constant representation into an invented scalar value.
    if source['constants']:raise ValueError('Constants require their own admitted inspection resolver')
    section('Constants',[row('Constants','No Constants declared')])
    domain_names={'definition':'Definition','admitted_evaluation':'Admitted evaluation',
        'requested_query_or_sample':'Requested query or sample','training':'Training observations',
        'held_validation':'Held validation observations'}
    for name,label in domain_names.items():
        domain=source['domains'][name];anchor=dict(kind='metadata',section='domains',pointer='/'+name)
        rows=[]
        if domain['status']!='available':
            rows.append(row('Coverage',domain['status'].replace('_',' ').capitalize()+': '+domain['reason'],anchor))
        else:
            representation=domain['representation']
            if representation['kind']!='cartesian_regions':raise ValueError('Unsupported readable domain representation')
            for index,region in enumerate(representation['regions']):
                for interval in region['intervals']:
                    if interval['lower']['kind']!='finite' or interval['upper']['kind']!='finite' or region['exclusions']:
                        raise ValueError('Unsupported readable interval endpoint or exclusions')
                    identity=interval['symbol_id'];left='[' if interval['lower_closed'] else '('
                    right=']' if interval['upper_closed'] else ')'
                    interval_text=left+exact_text(interval['lower']['value'],order)+', '+exact_text(interval['upper']['value'],order)+right
                    rows.append(row(symbols[identity]['label']+' · region '+str(index+1),interval_text+' · '+
                        unit_text(symbols[identity]['type']['unit']),dict(kind='domain',domain_id=domain['domain_id'])))
            rows.append(row('Qualification',domain['coverage']['qualified_statement'],anchor))
        section(label+' domain',rows)
    assumptions=source['scientific_assumptions']
    if assumptions:raise ValueError('Scientific assumptions require their own admitted readable profile')
    section('Assumptions',[row('Declared assumptions','No scientific assumptions declared')])
    status=source['scientific_status'];precision=status['source_precision']
    section('Scientific status',[
        row('Origin',status['origin']['statement']),
        row('Model class',status['mathematical_class'].replace('_',' ')),
        row('Source precision',', '.join(precision['representations'])+' · '+precision['source_exactness']+' source precision'),
        row('Displayed values','Exact representations of stored numbers; separate from physical exactness or evaluation accuracy.'),
        row('Evaluation',status['evaluation_snapshot']['state'].replace('_',' ')+': '+status['evaluation_snapshot']['reason']),
        row('Inference',source['inference']['status'].replace('_',' ')+': '+source['inference']['reason'])])
    metadata=source['metadata'];p=source['provenance']
    section('Origin',[row('Title',metadata['title']),row('Description',metadata['description']),
        row('Declaration',p['origin']['statement']),row('Producer',p['producer_id']+' · version '+p['producer_version'])],provenance)
    sources=[]
    for index, reference in enumerate(p['sources']):
        anchor = dict(kind='metadata', section='provenance', pointer='/sources/'+str(index))
        if reference['kind'] == 'canonical_dataset':
            # Full revision and carrier digest remain in Technical data. The
            # ordinary view identifies the canonical operand and its role.
            label, value = 'Source Dataset', reference['id']
        elif index == 0 and reference['kind'] == 'provider_model':
            label, value = 'Installed model provider', reference['id']+' · revision '+reference['revision']
        elif (reference['kind'] == 'provider_model' and
              reference['id'] == source['identity']['instance_id']+':retained-state'):
            label, value = 'Contained retained model state', 'revision '+reference['revision']
        else:
            label, value = 'Scientific source', reference['kind']+' · '+reference['id']
        sources.append(row(label, value, anchor))
    section('Scientific sources',sources or [row('Sources','No sources declared')],provenance)
    section('Transformations',[row(r['operation_id'].replace('_',' '),'Version '+r['operation_version']+' · '+r['qualification'].replace('_',' '),
        dict(kind='metadata',section='provenance',pointer='/transformations/'+str(i))) for i,r in enumerate(p['transformations'])] or
        [row('Transformations','No transformations declared')],provenance)
    result=dict(schema='gxtxt.function_inspection_presentation.v1',source_identities=identities,
        sections=sections,provenance_sections=provenance,parameter_values=parameters,mathematical_admission=False)
    if len(json.dumps(result,ensure_ascii=False).encode())>1048576 or sum(len(s['rows']) for s in sections+provenance)>512:
        raise ValueError('Readable Function inspection exceeds its original presentation budget')
    return result
