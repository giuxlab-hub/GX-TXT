"""Prepare canonical series publications and a Plot v4 panel from verified piecewise samples."""
# SPDX-License-Identifier: GPL-3.0-or-later
from hashlib import sha256
import json
import math
import re
import struct


def _interval_label(interval):
    def bound(key):
        exact = interval[key]['value']
        if exact['kind'] == 'integer':
            return exact['decimal']
        return exact['numerator']+'/'+exact['denominator']
    lower,upper = bound('lower'),bound('upper')
    opening = '[' if interval['lower_closed'] else '('
    closing = ']' if interval['upper_closed'] else ')'
    return f'{opening}{lower}, {upper}{closing}'


def piecewise_graph_outputs(grid, evaluation, binding, output_id):
    """Keep every connected interval as its own Dataset and Plot series."""
    if not isinstance(output_id,str) or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.-]{0,99}',output_id):
        raise ValueError('Choose a valid Dataset ID prefix of at most 100 characters.')
    dataset, execution = evaluation['dataset'],evaluation['evaluation']['receipt']
    result = evaluation['evaluation']['result']
    proof = grid['partition']
    source_profile = binding.get('read_contract', binding)['profile_sha256']
    missing = object()
    source_units = binding.get('source_unit_context_sha256', missing)
    if (grid['schema'] != 'gxtxt.math.piecewise-graph-grid.v1'
            or dataset['mathematical_dataset_admission'] is not True
            or dataset['id'] != binding['dataset_id']
            or dataset['provider_id'] != 'function.piecewise_real_v1'
            or dataset['definition_sha256'] != binding['source_definition_sha256']
            or dataset['unit_context_sha256'] != binding['unit_context_sha256']
            or dataset['carrier_sha256'] != binding['carrier_sha256']
            or not execution['registered_execution_performed']
            or execution['unit_context_sha256'] != dataset['unit_context_sha256']
            or dataset.get('source_unit_context_sha256', missing) != source_units
            or execution.get('source_unit_context_sha256', missing) != source_units
            or execution['profile_sha256'] != dataset['source_profile_sha256']
            or dataset['source_profile_sha256'] != source_profile
            or dataset['execution_profile_sha256'] != binding['profile_sha256']
            or result['schema'] != 'gxtxt.piecewise.binary64-result.v1'
            or proof['coordinate_unit'] != result['coordinate_unit'] or dataset['input_unit'] != result['coordinate_unit']
            or dataset['output_unit'] != result['unit'] or list(result['branch_order']) != proof['branch_order']):
        raise ValueError('The evaluated Function, graph plan, or Units differ from the selected source.')
    components = grid['components']
    if not 1 <= len(components) <= 64:
        raise ValueError('A single reviewed publication can contain 1 to 64 connected components.')
    vector = lambda key: result[key].ravel(order='F').tolist()
    x, y, branches = (vector(key) for key in ('xq','values','branch_indices'))
    coordinates = [value for row in components for value in row['coordinates']]
    packed = lambda seq: struct.pack(f'<{len(seq)}d',*seq)
    if (not 1 <= len(x) <= 4096 or not len(x)==len(y)==len(branches)==len(coordinates)==grid['coordinate_count']
            or packed(x)!=packed(coordinates) or execution['query_values_sha256']!=sha256(packed(x)).hexdigest()
            or not all(math.isfinite(v) for v in y)):
        raise ValueError('Graph samples differ from the actual registered execution.')
    children = {(r['branch_node_id'],r['value_node_id']):r for r in execution['branch_executions']}
    requests, series, offset = [], [], 0
    for row in components:
        interval = proof['intervals'][row['interval_index']]
        size = len(row['coordinates'])
        if (not size or any(row[k]!=interval[k] for k in ('branch_node_id','branch_id','value_node_id','predicate_node_id'))
                or interval['admitted_evaluation'] is not True or interval['requested_query_or_sample'] is False
                or any(value!=row['branch_index'] for value in branches[offset:offset+size])
                or (row['branch_node_id'],row['value_node_id']) not in children):
            raise ValueError('The graph component does not match its admitted source branch.')
        identifier = 'part'+str(row['interval_index']+1)
        dataset_id = output_id+'.'+identifier
        origin = dict(schema='gxtxt.piecewise.graph-source.v1',function_dataset=dataset['id'],
            carrier_sha256=dataset['carrier_sha256'],definition_sha256=dataset['definition_sha256'],
            unit_context_sha256=dataset['unit_context_sha256'],instance_id=dataset['instance_id'],
            scientific_revision=dataset['scientific_revision'],source_profile_sha256=dataset['source_profile_sha256'],
            execution_profile_sha256=dataset['execution_profile_sha256'],
            query_values_sha256=execution['query_values_sha256'],program_sha256=execution['program_sha256'],
            source_revision_sha256=sha256(dataset['revision'].encode()).hexdigest(),interval=interval,
            sample_interval=row['sample_interval'],
            interval_index=row['interval_index'],branch_index=row['branch_index'],
            sampled_first_hex=x[offset].hex(),sampled_last_hex=x[offset+size-1].hex())
        if source_units is not missing:
            origin['source_unit_context_sha256'] = source_units
        limits = _interval_label(row['sample_interval'])
        label = f"{row['branch_id']} · samples on {limits}"
        if len(label)>160:
            limits = row['sample_interval']
            left = 'included' if limits['lower_closed'] else 'excluded'
            right = 'included' if limits['upper_closed'] else 'excluded'
            label = f"Samples {identifier} · lower {left}, upper {right} (exact limits in Dataset provenance)"
        requests.append(dict(dataset_id=dataset_id,contract='table.generic',storage='csv',
            source='Piecewise Function sampling',source_dataset_ids=[dataset['id']],
            provenance=json.dumps(origin,ensure_ascii=False,separators=(',',':'),allow_nan=False),
            x_variable=dict(variable_id='x',dtype='float64',unit=dataset['input_unit'],display_label=proof['coordinate'],
                            coordinate_role='coordinate',axis_kind='explicit'),
            y_variable=dict(variable_id='response',dtype='float64',unit=dataset['output_unit'],display_label=label),
            x_values=x[offset:offset+size],y_values=y[offset:offset+size]))
        series.append(dict(id=identifier,dataset_id=dataset_id,x_variable_id='x',y_variable_id='response',
                           label=label,axis='left',kind='scatter' if size==1 else 'line_marker'))
        offset += size
    return requests, series


def _verify_internal_result(host, operation, result, array_paths):
    """Use the registered owner's original wire check and retire this call's private buffers."""
    import os
    from pathlib import Path
    from gxtxt_script_bridge_server import NumericArray, encode_value
    from gxtxt_scientific_binary_v1 import validate_buffer
    module = host.modules['MATHEMATICAL_MODEL_PROVIDER_API_v1']
    buffers = []
    try:
        for path in array_paths:
            value = result
            for field in path:
                value = value[field]
            if type(value) is not NumericArray:
                raise ValueError('Piecewise graph publication requires original numerical arrays.')
        wire = encode_value(result)
        for path in array_paths:
            leaf = wire
            for field in path:
                leaf = leaf['fields'][field]
            if 'binary' in leaf:
                scope = os.environ['GXTXT_BRIDGE_WORKSPACE']
                validate_buffer(scope,leaf['binary'])
                buffers.append(Path(scope)/leaf['binary']['resource_id'])
        module.validate_encoded_result(host,operation,result,wire)
    finally:
        try:
            module.finish_encoded_result(host,operation,result)
        finally:
            for path in buffers:
                path.unlink(missing_ok=True)


def publish_graph(host, args, planned, check_sources):
    """Drive the registered scientific and Plot owners from the original Function selection."""
    from gxtxt_script_bridge_server import NumericArray
    if len(args) != 3 or type(args[2]) is not dict:
        raise ValueError('Choose a Function, a sample allowance and graph publication options.')
    dataset_id,count,options = args
    required = {'output_id','title','expected_dataset_revision'}
    if not required <= set(options) <= required|{'window'}:
        raise ValueError('A graph publication needs the output ID, title and selected Dataset revision.')
    output_id,title,expected = (options[key] for key in ('output_id','title','expected_dataset_revision'))
    if (type(output_id) is not str or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.-]{0,99}',output_id)
            or type(title) is not str or not title.strip() or len(title)>256
            or type(expected) is not str or not 1 <= len(expected) <= 262144):
        raise ValueError('Invalid graph title, Dataset ID prefix or selected Dataset revision.')
    read = planned['function']
    api = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
    try:
        binding = dict(read['receipt'])
        if binding['dataset_revision'] != expected:
            raise ValueError('The selected Function changed before graph planning. Reload it and review again.')
        grid = json.loads(planned['plan_json'])
        check_sources()
        _verify_internal_result(host,'read_dataset_function',read,[('function_uint8',)])
    finally:
        host.modules[api].finish_encoded_result(host,'read_dataset_function',read)
    coordinates = [value for row in grid['components'] for value in row['coordinates']]
    evaluated = host.invoke_registered(api,'evaluate_dataset_function',[dataset_id,NumericArray(coordinates)])
    names = ('xq','values','branch_indices')
    _verify_internal_result(host,'evaluate_dataset_function',evaluated,[('evaluation','result',k) for k in names])
    result = dict(evaluated['evaluation']['result'])
    for key in names:
        result[key] = result[key].values
    evaluation = dict(dataset=evaluated['dataset'],evaluation=dict(receipt=evaluated['evaluation']['receipt'],result=result))
    requests,series = piecewise_graph_outputs(grid,evaluation,binding,output_id)
    check_sources()
    # The original Dataset authority compares the source revision and bytes
    # again while it holds the lock for the complete create-only batch.
    committed = host.as_dict(host.call('::GX::MathematicsExplorer::_publishPiecewiseSamples',host.session,
        host.module_id,dataset_id,expected,binding['carrier_sha256'],requests))
    ids = [str(item) for item in host.as_list(committed['dataset_ids'])]
    outcome = dict(dataset_ids=ids, output_count=int(committed['output_count']),
                   atomic=bool(int(committed['atomic'])))
    try:
        host.record_publications(outcome)
    except Exception as error:
        outcome.update(status='dataset_receipt_failed', message=str(error))
        return outcome
    plot = lambda operation,*arguments: host.invoke_registered('PLOT_DATASET_API_v4',operation,list(arguments))
    stage = 'create'
    try:
        spec = plot('new_spec','plot.dataset.xy',title)
        spec['panels'][0]['axes'] = dict(x=dict(label=grid['partition']['coordinate'],display_unit=result['coordinate_unit']),
                                        y_left=dict(label='Function value',display_unit=result['unit']))
        spec['panels'][0]['series'] = series
        spec['native_presentation'] = dict(schema='GXTXT_NATIVE_GRAPH_PRESENTATION_v1',legend=dict(placement='above'))
        if not plot('validate_spec',spec):
            raise ValueError('The Plot owner refused the sampled graph specification.')
        outcome['graph'] = plot('create_plot',spec,'variant')
        stage = 'render'
        plot('render',outcome['graph'])
    except Exception as error:
        if stage == 'create' and hasattr(error, 'created_plot'):
            outcome.update(graph=error.created_plot, graph_stage=error.plot_stage)
        outcome.update(status='graph_'+stage+'_failed',message=str(error))
        return outcome
    outcome['status'] = 'rendered'
    return outcome
