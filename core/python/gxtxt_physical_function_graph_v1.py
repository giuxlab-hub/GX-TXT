"""Publish separate native Plot series from authenticated physical Function samples."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
from hashlib import sha256
import json
import math
import re
import struct

from gxtxt_piecewise_graph_grid_v1 import _inside_edge
from gxtxt_piecewise_graph_publication_v1 import _interval_label, _verify_internal_result
from gxtxt_script_bridge_server import NumericArray


API = 'MATHEMATICAL_MODEL_PROVIDER_API_v1'
QUANTITY = 'function.quantity_real_ast_v1'
MIXED = 'function.quantity_pointwise_sum_v1'
SCALED = 'polynomial.scaled_binary64_v1'
FITTED = 'function.accepted_polynomial_v1'
FOURIER = 'function.fourier_partial_sum_v1'
SUPPORTED = (QUANTITY, MIXED, SCALED, FITTED, FOURIER)


def _settings(args):
    dataset_id, count, options = args
    if type(count) not in (int, float) or not 1 <= count <= 4096 or int(count) != count:
        raise ValueError('Choose an integer sample allowance between 1 and 4096.')
    required = {'output_id','title','expected_dataset_revision'}
    if type(options) is not dict or not required <= options.keys() <= required | {'window'}:
        raise ValueError('Choose an output ID, Graph title and reviewed Function revision.')
    prefix, title, revision = (options[k] for k in ('output_id','title','expected_dataset_revision'))
    if (type(prefix) is not str or not re.fullmatch(r'[A-Za-z][A-Za-z0-9_.-]{0,99}', prefix)
            or type(title) is not str or not title.strip() or len(title) > 256
            or type(revision) is not str or not 1 <= len(revision) <= 262144):
        raise ValueError('Invalid output ID, Graph title or reviewed Function revision.')
    window = None
    if 'window' in options:
        bounds = options['window']
        if type(bounds) is not dict or set(bounds) != {'lower', 'upper'}:
            raise ValueError('A Graph window requires both lower and upper coordinates.')
        values = [bounds[k] for k in ('lower','upper')]
        if any(type(x) not in (int,float) or not math.isfinite(x) or float(x) != x for x in values) or values[0] > values[1]:
            raise ValueError('Choose finite, ordered binary64 limits in the original coordinate unit.')
        window = tuple(Fraction.from_float(float(x)) for x in values)
    return dataset_id, int(count), prefix, title, revision, window


def _coverage(read):
    source = read.source
    context = read.context
    work_limit = min(1000000, source['evaluation_policy']['budgets']['max_primitive_work'])
    if context.provider == QUANTITY:
        quantity = context.owners['quantity_real_ast_function_v1']
        request = quantity.QuantityRanges(source, context.unit_authority, work_limit)
    else:
        request = context.owners['domain_semantics_v1']._Request(source, context.unit_authority, work_limit)
    domains = [request.domain(source['domains'][key],key)
               for key in ('definition','admitted_evaluation','requested_query_or_sample')]
    if any(domain is None or len(domain['order']) != 1 for domain in domains[:2]):
        raise ValueError('A physical Graph requires an admitted scalar coordinate domain.')
    domains = [domain for domain in domains if domain is not None]
    for domain in domains[1:]:
        request.compatible(domains[0], domain)
    coordinate, = domains[0]['order']
    if context.provider == QUANTITY:
        quantity.add_quantity_partition_cuts(request, (coordinate,))
    return request, domains, coordinate


def _branches(request, coordinate, cell):
    """Prove the active branches over a whole Cartesian atom, including nested expressions."""
    active, visited, guards = [], set(), {}
    def visit(identity):
        if identity in visited:
            return
        request.charge()
        visited.add(identity)
        node = request.nodes[identity]
        if node['operator_id'] == 'gxtxt.math.piecewise.v1':
            choices = []
            for child in node['children']:
                branch = request.nodes[child]
                predicate, value = branch['children']
                match = request.infer(predicate, {coordinate:cell}, guards)
                if type(match) is not bool:
                    raise ValueError('The source branch is ambiguous on a Graph interval.')
                if match:
                    choices.append((branch, value))
            if len(choices) != 1:
                raise ValueError('The Graph interval requires exactly one active physical branch.')
            branch, value = choices[0]
            active.append((branch['id'], branch['attributes']['branch_id']))
            visit(value)
        else:
            for child in node['children']:
                visit(child)
    visit(request.source['definition']['root_node_id'])
    return tuple(active)


def _finite_endpoint(bound):
    """Encode the exact finite rational bound recorded in the derived Dataset."""
    if bound.denominator == 1:
        value = dict(kind='integer', decimal=str(bound.numerator))
    else:
        value = dict(kind='rational', numerator=str(bound.numerator), denominator=str(bound.denominator))
    return dict(kind='finite', value=value)


def _grid(selected, physical, count, window):
    req, domains, coordinate = physical
    cuts = req.cuts[coordinate]
    if selected is not physical:
        other, _, independent = selected
        cuts.update(other.cuts[independent])
    if window is not None:
        cuts.update(window)
    if 2 * len(cuts) + 1 > 65536:
        raise ValueError('The physical Graph exceeds the exact Cartesian cell allowance.')
    spans = []
    for cell, witness in req.atoms(coordinate):
        if window is not None and not window[0] <= witness <= window[1]:
            continue
        if not all(req.inside(domain, {coordinate:witness}) for domain in domains):
            continue
        if selected is not physical and not all(other.inside(domain, {independent:witness}) for domain in selected[1]):
            continue
        branches = _branches(req, coordinate, cell)
        if spans:
            previous, label = spans[-1]
            if label == branches and previous.upper == cell.lower and (previous.upper_closed or cell.lower_closed):
                spans[-1] = type(cell)(previous.lower, cell.upper, previous.lower_closed, cell.upper_closed), branches
                continue
        spans.append((cell, branches))
    if not spans:
        raise ValueError('The selected Graph window contains no admitted coordinate.')
    if len(spans) > 64:
        raise ValueError('The selected Graph exceeds the 64-component Dataset batch limit.')
    rows = _sample_spans([(s.lower,s.upper,s.lower_closed,s.upper_closed,branches)
                         for s,branches in spans],count)
    req.authority.assert_current()
    return rows


def _sample_spans(spans, count):
    """Choose ordered binary64 points inside each exact connected interval."""
    rows, counts = [], []
    for lower, upper, lower_closed, upper_closed, branches in spans:
        if lower is None or upper is None:
            raise ValueError('Enter a finite Graph window for the unbounded Function.')
        first = _inside_edge(lower, lower_closed, True)
        last = _inside_edge(upper, upper_closed, False)
        if first is None or last is None or first > last:
            raise ValueError('A nonempty Graph interval has no representable binary64 coordinate.')
        interval = dict(lower=_finite_endpoint(lower),upper=_finite_endpoint(upper),
                        lower_closed=lower_closed, upper_closed=upper_closed)
        rows.append(dict(interval=interval, branches=branches, first=first, last=last))
        counts.append(1 if first == last else 2)
    if sum(counts) > count:
        raise ValueError('The sample allowance cannot represent every selected Graph interval.')
    expandable = [i for i,n in enumerate(counts) if n == 2]
    if expandable:
        share, extra = divmod(count-sum(counts),len(expandable))
        for rank,i in enumerate(expandable):
            counts[i] += share + int(rank < extra)
    for row,n in zip(rows,counts,strict=True):
        lo, hi = (Fraction.from_float(row[k]) for k in ('first','last'))
        points = [row['first']]
        for i in range(1,n-1):
            x = float(lo + (hi-lo)*i/(n-1))
            if points[-1] < x < row['last']:
                points.append(x)
        if row['first'] < row['last']:
            points.append(row['last'])
        row['x'] = points
    return rows


def _check_read(host, read):
    _verify_internal_result(host,'read_dataset_function',read,[('function_uint8',)])


def _plan_polynomial(read, count, window):
    # The held read already validates the exact retained model and its native
    # domain. The two polynomial providers only admit a finite closed interval.
    if read.context.provider == FITTED:
        lo, hi = map(Fraction.from_float, read.owner._handoff(read.source)['evaluation_domain'])
    else:
        domains = read.source['domains']
        definition = read.owner._interval(domains['definition'],'support.definition','mathematical_definition')
        admitted = read.owner._interval(domains['admitted_evaluation'],'support.admitted','declared_admission')
        requested = read.owner._interval(domains['requested_query_or_sample'],'support.requested','requested_queries')
        lo, hi = max(definition[0],admitted[0],requested[0]), min(definition[1],admitted[1],requested[1])
    return _closed_grid((lo,hi),count,window)


def _closed_grid(bounds, count, window):
    lo, hi = bounds
    if window is not None:
        lo, hi = max(lo,window[0]), min(hi,window[1])
    if lo > hi:
        raise ValueError('The selected Graph window contains no admitted coordinate.')
    return _sample_spans([(lo,hi,True,True,())],count)


def _fourier_source(read):
    """Capture the order, basis and original scientific citations of the admitted model."""
    fit, publication, retained_order = read.owner.facts(read.source)
    observed, reconstruction, job, actor = read.source['provenance']['sources']
    return dict(retained_order=retained_order,fit_order=fit['fit_order'],
                observation_source=observed,reconstruction_source=reconstruction,publication_job=job,
                representation_actor=actor,review_sha256=publication['review_sha256'],
                state_projection_sha256=read.source['definition']['retained_model']['state_projection_sha256'],
                coefficients_sha256=_digest(fit['coefficients']),basis=fit['basis'],origin_time=fit['origin_time'],
                period=fit['period'],fundamental_angular_frequency=fit['fundamental_angular_frequency'],
                training_domain=fit['observation_bounds'],evaluation_domain=fit['display_bounds'],
                coordinate_unit=fit['time_unit'],response_unit=fit['response_unit'])


def _plan(host, read, count, window, fourier=None):
    if count > read.source['evaluation_policy']['budgets']['max_samples']:
        raise ValueError('The Graph exceeds the saved Function sample allowance.')
    if read.context.provider == FOURIER:
        bounds = [Fraction.from_float(float(value)) for value in fourier['evaluation_domain']]
        rows = _closed_grid(bounds,count,window)
        _check_read(host,read)
        return rows
    if read.context.provider in (SCALED,FITTED):
        rows = _plan_polynomial(read,count,window)
        _check_read(host,read)
        return rows
    selected = _coverage(read)
    if read.context.provider == QUANTITY:
        rows = _grid(selected, selected, count, window)
        _check_read(host, read)
        return rows
    references = [node['attributes'] for node in read.source['definition']['nodes'][:2]]
    _check_read(host, read)
    for attributes in references:
        ref = attributes['source']
        child = host.invoke_registered(API,'read_dataset_function',[ref['id']])
        try:
            receipt = child['receipt']
            revision = child.context._text(host.call('::GX::_datasetRevisionPortableFromToken',receipt['dataset_revision']))
            if (receipt['carrier_sha256'] != ref['content_sha256'] or revision != ref['revision']
                    or receipt['source_definition_sha256'] != attributes['source_definition_sha256']):
                raise ValueError('A referenced Function changed before Graph planning.')
            rows = _grid(selected, _coverage(child), count, window) if child.context.provider == QUANTITY else None
            _check_read(host, child)
            if rows is not None:
                return rows
        finally:
            host.modules[API].finish_encoded_result(host,'read_dataset_function',child)
    raise ValueError('The saved sum no longer identifies its declared physical operand.')


def _digest(values):
    return sha256(struct.pack(f'<{len(values)}d', *values)).hexdigest()


def _validated_samples(host, sample, provider):
    paths = [('evaluation','result',k) for k in ('xq','yq')]
    if provider == FITTED:
        paths += [('evaluation','result',k) for k in ('physical_points','is_extrapolated')]
    if provider == SCALED:
        values = sample['evaluation']['result']
        # The original retained Numeric bridge can emit a scalar for one row.
        paths = [path for path in paths if type(values[path[-1]]) is not float]
    _verify_internal_result(host,'evaluate_dataset_function',sample,paths)


def _physical_values(value):
    return [value] if type(value) is float else value.values.tolist()


def _outputs(binding, grid, sampled, prefix, labels, reviewed_revision, run_backend, fit_domains, fourier=None):
    dataset = sampled['dataset']
    execution = sampled['evaluation']['receipt']
    result = sampled['evaluation']['result']
    provider = binding['provider_id']
    x, y = (_physical_values(result[k]) for k in ('xq','yq'))
    coordinate_unit, response_unit = dataset['input_unit'], dataset['output_unit']
    planned = [x for row in grid for x in row['x']]
    computed_values = _digest(y)
    if provider == SCALED:
        numeric_actor = execution['backend_closure_sha256']
        if (numeric_actor != run_backend or execution['query_count'] != len(planned)
                or execution['child_runtime_pid'] < 1
                or not execution['source_backend_and_unit_authority_checked']
                or result['derivative_order'] != 0
                or execution['unit_context_sha256'] != binding['unit_context_sha256']
                or not all(re.fullmatch('[a-f0-9]{64}', execution[k])
                           for k in ('child_runtime_before_sha256','child_runtime_after_sha256'))):
            raise ValueError('The original retained Numeric child did not prove the reviewed Graph query.')
        if execution['profile_sha256'] != dataset['source_profile_sha256']:
            raise ValueError('The original retained Numeric query differs from the saved Graph profile.')
        read_contract = binding.get('read_contract')
        if read_contract is not None:
            source_backend = read_contract['backend_sha256']
            if ('source_backend_sha256' not in dataset or 'execution_backend_sha256' not in dataset
                    or dataset['source_backend_sha256'] != source_backend
                    or dataset['execution_backend_sha256'] != run_backend):
                raise ValueError('The original historical retained Numeric backend proof differs from the Graph source.')
        else:
            # A current-only read binds the installed backend through its
            # original context, and its evaluated receipt must attest to it.
            source_backend = run_backend
            if 'source_backend_sha256' in dataset or 'execution_backend_sha256' in dataset:
                raise ValueError('The retained Numeric receipt reports an unexpected historical backend.')
    else:
        if provider == FOURIER:
            # The authenticated public Fourier receipt cites the registered Numeric entry.
            registration = sampled['evaluation'].registration
            numeric_actor = registration['entry_source']['raw_sha256']
            if (registration['provider_id'] != 'math.numeric' or execution['numeric_operation'] != 'curve_model_evaluate'
                    or execution['numeric_source_sha256'] != numeric_actor
                    or execution['schema'] != 'gxtxt.retained-fourier.evaluation.v1'
                    or result['schema'] != 'gxtxt.retained-fourier.binary64-result.v1'
                    or (coordinate_unit,response_unit) != (fourier['coordinate_unit'],fourier['response_unit'])
                    or execution['unit_context_sha256'] != binding['unit_context_sha256']
                    or execution['profile_sha256'] != dataset['source_profile_sha256']
                    or any(execution[k] != fourier[k] for k in ('retained_order','fit_order','review_sha256'))):
                raise ValueError('The registered Fourier samples differ from the reviewed model, order or units.')
        else:
            numeric_actor = execution['numeric_actor_sha256']
        if (coordinate_unit,response_unit,computed_values) != (result['coordinate_unit'],result['unit'],execution['result_values_sha256']):
            raise ValueError('The registered Graph sample units or result values changed.')
    if (dataset['id'] != binding['dataset_id'] or dataset['carrier_sha256'] != binding['carrier_sha256']
            or dataset['definition_sha256'] != binding['source_definition_sha256']
            or dataset['unit_context_sha256'] != binding['unit_context_sha256']
            or dataset['source_profile_sha256'] != binding.get('read_contract',binding)['profile_sha256']
            or dataset['execution_profile_sha256'] != binding['profile_sha256']
            or dataset['provider_id'] != binding['provider_id'] or not execution['registered_execution_performed']
            or dataset['revision'] != reviewed_revision
            or (provider == SCALED and dataset.get('source_unit_context_sha256',dataset['unit_context_sha256'])
                != binding.get('source_unit_context_sha256',binding['unit_context_sha256']))
            or len(planned) != len(x) or len(x) != len(y)
            or not all(math.isfinite(v) for v in x + y)
            or _digest(planned) != _digest(x) or _digest(x) != execution['query_values_sha256']):
        raise ValueError('The registered Graph samples differ from the reviewed Function or numerical result.')
    provenance = dict(schema='gxtxt.physical-function.graph-source.v1',function_dataset=dataset['id'],
                      provider_id=dataset['provider_id'],carrier_sha256=dataset['carrier_sha256'],
                      definition_sha256=dataset['definition_sha256'],unit_context_sha256=dataset['unit_context_sha256'],
                      instance_id=dataset['instance_id'],scientific_revision=dataset['scientific_revision'],
                      source_profile_sha256=dataset['source_profile_sha256'],execution_profile_sha256=dataset['execution_profile_sha256'],
                      source_revision_sha256=sha256(dataset['revision'].encode()).hexdigest(),
                      query_values_sha256=execution['query_values_sha256'], result_values_sha256=computed_values,
                      numeric_actor_sha256=numeric_actor,
                      execution_receipt_sha256=sha256(json.dumps(execution,sort_keys=True,separators=(',',':')).encode()).hexdigest())
    extrapolated = set(execution.get('fit_extrapolated_positions',[]))
    if provider == SCALED:
        provenance.update(source_backend_sha256=source_backend,execution_backend_sha256=numeric_actor,
                          source_unit_context_sha256=binding.get('source_unit_context_sha256',binding['unit_context_sha256']),
                          state_projection_sha256=execution['state_projection_sha256'],
                          sampling_qualification='declared_support_no_training_observations',
                          child_runtime_before_sha256=execution['child_runtime_before_sha256'],
                          child_runtime_after_sha256=execution['child_runtime_after_sha256'])
    elif provider == FOURIER:
        training = fourier['training_domain']
        extrapolated = {i for i,value in enumerate(x) if value < training[0] or value > training[1]}
        provenance.update(fourier,numeric_operation=execution['numeric_operation'],
                          sampling_qualification='retained_fourier_observed_time_bounds')
    elif provider == FITTED:
        training, admitted, orientation = fit_domains
        flags = result['is_extrapolated'].values.tolist()
        if ((execution['training_domain'],execution['evaluation_domain'],result['orientation']) != fit_domains
                or flags != [p < training[0] or p > training[1] for p in x]):
            raise ValueError('The original fitted Graph samples differ from their training qualification.')
        extrapolated = {i for i,flag in enumerate(flags) if flag}
        provenance.update(sampling_qualification='accepted_fit_training_axis_bounds',
                          fit_state_sha256=execution['fit_state_sha256'],orientation=result['orientation'],
                          training_domain=training,evaluation_domain=execution['evaluation_domain'])
    elif 'operand_receipts' in execution:
        provenance['operand_receipts'] = execution['operand_receipts']
    else:
        provenance['program_sha256'] = execution['program_sha256']
    requests, series, start = [], [], 0
    for index,row in enumerate(grid,1):
        stop = start + len(row['x'])
        part = f'part{index}'
        ds = prefix+'.'+part
        label = _interval_label(row['interval']) + ' ' + coordinate_unit
        if len(label) > 145:
            label = f'Component {index} (exact bounds in Dataset provenance)'
        qualification = sorted(i-start for i in extrapolated if start <= i < stop)
        if qualification:
            label += ' · extrapolated samples'
        origin = dict(provenance,component=index,interval=row['interval'],branch_nodes=row['branches'],
                      first_coordinate_hex=x[start].hex(),last_coordinate_hex=x[stop-1].hex(),
                      component_coordinate_sha256=_digest(x[start:stop]),component_values_sha256=_digest(y[start:stop]))
        if provider in (FITTED,FOURIER) or 'operand_receipts' in execution:
            origin['fit_extrapolated_positions'] = qualification
        requests.append(dict(dataset_id=ds,contract='table.generic',storage='csv',source='Physical Function sampling',
            source_dataset_ids=[dataset['id']],provenance=json.dumps(origin,ensure_ascii=False,separators=(',',':')),
            x_variable=dict(variable_id='x',dtype='float64',unit=coordinate_unit,display_label=labels[0],
                            coordinate_role='coordinate',axis_kind='explicit'),
            y_variable=dict(variable_id='response',dtype='float64',unit=response_unit,display_label=labels[1]),
            x_values=x[start:stop],y_values=y[start:stop]))
        series.append(dict(id=part,dataset_id=ds,x_variable_id='x',y_variable_id='response',label=label,
                           axis='left',kind='scatter' if stop-start == 1 else 'line_marker'))
        start = stop
    return requests, series


def publish_graph(host, args, read, check_sources):
    dataset_id, count, prefix, title, revision, window = _settings(args)
    binding = read['receipt']
    if (binding['dataset_id'] != dataset_id or binding['dataset_revision'] != revision
            or binding['provider_id'] not in SUPPORTED or not binding['sample_evaluation_available']):
        raise ValueError('Select the current revision of a physical Function with numerical sampling permission.')
    labels = [next(s['label'] for s in read.source['symbols'] if s['role'] == role) for role in ('free_input','output')]
    entry = host.call('::GX::FunctionObject::_algebraOperand',read.token)
    reviewed_revision = read.context._text(host.call('::GX::_datasetRevisionPortableFromToken',revision))
    run_backend = read.context.backend_sha256 if binding['provider_id'] == SCALED else None
    fit_domains = None
    if binding['provider_id'] == FITTED:
        fit = read.owner._handoff(read.source)
        fit_domains = (fit['training_domain'],fit['evaluation_domain'],fit['orientation'])
    fourier = _fourier_source(read) if binding['provider_id'] == FOURIER else None
    grid = _plan(host, read, count, window, fourier)
    coordinates = [x for row in grid for x in row['x']]
    check_sources()
    sample = host.invoke_registered(API, 'evaluate_dataset_function',[dataset_id,NumericArray(coordinates)])
    outcome = {}
    stage = 'dataset_commit'
    try:
        _validated_samples(host,sample,binding['provider_id'])
        requests, series = _outputs(binding,grid,sample,prefix,labels,reviewed_revision,run_backend,fit_domains,fourier)
        evaluation = sample['evaluation']
        entries, carriers = (evaluation.entries,evaluation.carriers) if binding['provider_id'] == MIXED else ([],[])
        check_sources()
        batch = host.as_dict(host.tcl.call('::GX::MathematicsExplorer::_publishPhysicalFunctionSamples',
            host.session,host.module_id,entry,binding['carrier_sha256'],tuple(entries),tuple(carriers),host.tcl_arg(requests)))
        # Receipt identities come only from the acknowledged create-only batch.
        stage = 'dataset_receipt'
        outcome['dataset_ids'] = [str(value) for value in host.as_list(batch['dataset_ids'])]
        outcome['output_count'] = int(batch['output_count'])
        outcome['atomic'] = bool(int(batch['atomic']))
        outcome['publication_ledger'] = 'unconfirmed'
        stage = 'publication_ledger'
        host.record_publications(outcome)
        outcome['publication_ledger'] = 'recorded'
    except BaseException as error:
        try:
            host.modules[API].finish_encoded_result(host,'evaluate_dataset_function',sample)
        except Exception as retirement:
            error.add_note(f'Function sample read retirement failed: {retirement}')
        if not outcome.get('dataset_ids') or not isinstance(error, Exception):
            raise
        return dict(outcome,status=stage+'_failed',message=str(error))
    stage = 'sample_read_retirement'
    try:
        host.modules[API].finish_encoded_result(host,'evaluate_dataset_function',sample)
        stage = 'dataset_receipt'
        stored = [host.as_dict(row) for row in host.as_list(batch['datasets'])]
        def check_published():
            for row in stored:
                payload = host.as_dict(host.call('::GX::sessionInspectionDatasetPayload',row['dataset_id'],host.session))
                if str(payload['sha256']) != str(row['sha256']):
                    raise ValueError('A published sample Dataset changed before the Graph operation completed.')
        plot = lambda operation,*arguments: host.invoke_registered('PLOT_DATASET_API_v4',operation,list(arguments))
        stage = 'graph_create'
        spec = plot('new_spec','plot.dataset.xy',title)
        panel = spec['panels'][0]
        # Native Plot derives each caption from the sampled variable's display label and unit.
        panel['axes'] = dict(x=dict(display_unit=sample['dataset']['input_unit']),
                             y_left=dict(display_unit=sample['dataset']['output_unit']))
        panel['series'] = series
        spec['native_presentation'] = dict(schema='GXTXT_NATIVE_GRAPH_PRESENTATION_v1',legend=dict(placement='above'))
        if not plot('validate_spec',spec):
            raise ValueError('The Plot owner refused the sampled physical Graph specification.')
        check_published()
        outcome['graph'] = plot('create_plot',spec,'variant')
        outcome['graph_render'] = 'unconfirmed'
        stage = 'graph_render'
        check_published()
        plot('render',outcome['graph'])
        outcome['graph_render'] = 'rendered'
        stage = 'published_dataset_recheck'
        check_published()
    except Exception as error:
        if hasattr(error,'created_plot'):
            outcome.update(graph=error.created_plot,graph_stage=error.plot_stage,graph_render='unconfirmed')
        return dict(outcome,status=stage+'_failed',message=str(error))
    return dict(outcome,status='rendered')
