"""Publish source-bound selected terms as an explicit canonical Graph overlay."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import json
import math
import re
import struct


def outputs(evaluation, binding, prefix):
    dataset = evaluation['dataset']
    execution, result = (evaluation['evaluation'][k] for k in ('receipt','result'))
    expected = {'id':'dataset_id','carrier_sha256':'carrier_sha256',
        'definition_sha256':'source_definition_sha256','unit_context_sha256':'unit_context_sha256',
        'execution_profile_sha256':'profile_sha256','revision':'portable_revision'}
    if (any(dataset[k]!=binding[saved] for k,saved in expected.items())
            or dataset['mathematical_dataset_admission'] is not True
            or execution['registered_execution_performed'] is not True
            or execution['profile_sha256']!=dataset['source_profile_sha256']
            or execution['unit_context_sha256']!=dataset['unit_context_sha256']
            or result['schema']!='gxtxt.finite-polynomial.binary64-terms.v1'
            or result['order']!='one_column_per_requested_index'
            or (dataset['input_unit'],dataset['output_unit'])!=(result['coordinate_unit'],result['unit'])):
        raise ValueError('Selected term results do not match the held Function or original Unit context.')
    x, indices, values = (result[k].values.tolist() for k in ('xq','indices','values'))
    n,count = result['coordinate_count'],result['term_count']
    if (not 1<=count<=16 or not 1<=n<=4096 or len(x)!=n or len(indices)!=count or len(values)!=n*count
            or any(not math.isfinite(v) for v in values)
            or sha256(struct.pack(f'<{n}d',*x)).hexdigest()!=execution['query_values_sha256']):
        raise ValueError('Selected term overlay exceeds its bounded ordered shape.')
    requests,series = [],[]
    for ordinal,index in enumerate(indices,1):
        identity = f'term{ordinal}'
        dataset_id = prefix+'.'+identity
        label = f'Index {int(index)} ({ordinal})'
        provenance = dict(schema='gxtxt.finite.graph-source.v1',function_dataset=dataset['id'],
            carrier_sha256=dataset['carrier_sha256'],definition_sha256=dataset['definition_sha256'],
            unit_context_sha256=dataset['unit_context_sha256'],instance_id=dataset['instance_id'],
            scientific_revision=dataset['scientific_revision'],source_profile_sha256=dataset['source_profile_sha256'],
            execution_profile_sha256=dataset['execution_profile_sha256'],query_values_sha256=execution['query_values_sha256'],
            program_sha256=execution['program_sha256'],source_revision_sha256=sha256(dataset['revision'].encode()).hexdigest(),
            exact_index=int(index),selection_ordinal=ordinal,series_id=identity,error_scope=result['error_scope'])
        requests.append(dict(dataset_id=dataset_id,contract='table.generic',storage='csv',
            source='Finite Function selected term',source_dataset_ids=[dataset['id']],
            provenance=json.dumps(provenance,separators=(',',':')),
            x_variable=dict(variable_id='x',dtype='float64',unit=dataset['input_unit'],display_label='Coordinate',
                            coordinate_role='coordinate',axis_kind='explicit'),
            y_variable=dict(variable_id='response',dtype='float64',unit=dataset['output_unit'],display_label=label),
            x_values=x,y_values=values[(ordinal-1)*n:ordinal*n]))
        series.append(dict(id=identity,dataset_id=dataset_id,x_variable_id='x',y_variable_id='response',
                           label=label,axis='left',kind='scatter'))
    return requests,series


def publish(host, args, read, verify, check_source):
    dataset_id,coordinates,selection,options = args
    if type(options) is not dict or set(options)!={'output_id','title','expected_dataset_revision'}:
        raise ValueError('Select a new output prefix, a title and the current source revision.')
    output,title,revision = (options[k] for k in ('output_id','title','expected_dataset_revision'))
    if (type(output) is not str or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.-]{0,99}',output)
            or type(title) is not str or not 1<=len(title.strip())<=256
            or type(revision) is not str or not 1<=len(revision)<=262144):
        raise ValueError('Invalid overlay output prefix, title or canonical revision.')
    binding = dict(read['receipt'])
    if binding['dataset_revision']!=revision:
        raise ValueError('The original Function changed before selected term sampling.')
    binding['portable_revision'] = read.context._text(host.call('::GX::_datasetRevisionPortableFromToken',revision))
    api='MATHEMATICAL_MODEL_PROVIDER_API_v1'
    owner=host.modules[api]
    indices,_=owner._selected_terms(selection)
    if len(indices)>16:
        raise ValueError('A Graph may publish at most 16 selected term series.')
    verify(host,'read_dataset_function',read,[('function_uint8',)])
    check_source()
    evaluated=host.invoke_registered(api,'evaluate_dataset_terms',[dataset_id,coordinates,selection])
    verify(host,'evaluate_dataset_terms',evaluated,
           [('evaluation','result',name) for name in ('xq','indices','formed_terms','values')])
    requests,series=outputs(evaluated,binding,output)
    check_source()
    committed=host.as_dict(host.call('::GX::MathematicsExplorer::_publishPiecewiseSamples',host.session,
        host.module_id,dataset_id,revision,binding['carrier_sha256'],requests))
    result=dict(dataset_ids=[str(item) for item in host.as_list(committed['dataset_ids'])],
                output_count=int(committed['output_count']),atomic=bool(int(committed['atomic'])))
    try:
        host.record_publications(result)
    except Exception as error:
        result.update(status='dataset_receipt_failed',message=str(error))
        return result
    plot=lambda operation,*values:host.invoke_registered('PLOT_DATASET_API_v4',operation,list(values))
    stage='create'
    try:
        spec=plot('new_spec','plot.dataset.xy',title)
        spec['panels'][0]['axes']=dict(x=dict(label='Coordinate',display_unit=evaluated['dataset']['input_unit']),
            y_left=dict(label='Selected term',display_unit=evaluated['dataset']['output_unit']))
        spec['panels'][0]['series']=series
        if not plot('validate_spec',spec):
            raise ValueError('The Plot owner refused the selected term overlay.')
        result['graph']=plot('create_plot',spec,'variant')
        stage='render'
        plot('render',result['graph'])
    except Exception as error:
        if stage=='create' and hasattr(error,'created_plot'):
            result.update(graph=error.created_plot,graph_stage=error.plot_stage)
        result.update(status='graph_'+stage+'_failed',message=str(error))
        return result
    result['status']='rendered'
    return result
