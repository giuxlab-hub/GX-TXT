"""Evaluate the two authentic source owners in inner-then-outer order."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
from hashlib import sha256
import struct

from gxtxt_finite_function_evaluation_v1 import FiniteEvaluation, NumericArray, encoded, fail, packed, vector
from gxtxt_function_object_host_v1 import _end, _stage_start, evaluate_dataset, read

PROVIDER='function.quantity_nested_polynomial_v1'
WIRE='urn:gxtxt:mathematics:nested-polynomial-evaluation-wire:v1'


class CompositeCustody:
    """Hold the result and both original canonical revisions through Bridge egress."""
    def __init__(self, context, budget, entries, carriers):
        self.context,self.budget=context,budget
        self.entries,self.carriers=entries,carriers

    def check(self):
        host=self.context.host
        host.tcl.call('::GX::datasetAuthorityTransaction',host.session,
                      '::GX::FunctionObject::_checkAlgebraOperands',host.session,
                      tuple(self.entries),tuple(self.carriers))
        self.context.remaining_ms()


class NestedEvaluation(FiniteEvaluation):
    wire_schema = WIRE
    vector_fields = ('xq','yq')


def _query(admitted, queries):
    context,source=admitted.context,admitted.source
    policy=source['evaluation_policy']
    if (context.provider!=PROVIDER or context.bridge_operation!='evaluate_dataset_function'
            or policy['operations']!=['evaluate'] or policy['precision_intent']!='binary64'):
        fail('EvaluationPolicy','The stored nested Function has no original registered evaluation grant.')
    x=[float(value) for value in queries.values]
    declaration=context.declaration.declaration()
    operation,=[row for row in declaration['operations'] if row['operation_id']=='evaluate']
    caps=policy['budgets']
    budget={key:min(declaration['budget'][key],operation['budget'][key],caps[limit])
            for key,limit in (('max_work_units','max_primitive_work'),('max_output_bytes','max_retained_bytes'))}
    if not 1<=len(x)<=min(caps['max_samples'],4096) or 32*len(x)>budget['max_output_bytes']:
        fail('EvaluationBudget','The nested query exceeds its original sample or byte allowance.')
    definition=dict(recipe=admitted.owner.recipe(source),
                    queries=[dict(kind='binary64',bits=struct.pack('>d',value).hex()) for value in x])
    context.declaration.prepare_arguments('evaluate',encoded(definition))
    request=context.owners['domain_semantics_v1']._Request(source,context.unit_authority,budget['max_work_units'])
    support=request.domain(source['domains']['admitted_evaluation'],'admitted_evaluation')
    request.charge(len(x))
    for index,value in enumerate(x):
        if not request.inside(support,{'u':Fraction.from_float(value)}):
            fail('QueryDomain',f'Coordinate {index+1} lies outside the original inner support.')
    return x,budget


def _source_stage(host, attrs, source_queries, numbers, deadline, provider, expected_input, expected_output=None):
    child=evaluate_dataset(host,attrs['source']['id'],source_queries,_stage_start(deadline),operand_node=attrs)
    try:
        stored=child['dataset']
        result,receipt=child['evaluation']['result'],child['evaluation']['receipt']
        x=vector(result,'xq',len(numbers)); y=vector(result,'yq',len(numbers))
        query_hash, output_hash = (sha256(packed(values)).hexdigest() for values in (numbers,y))
        if (stored['provider_id']!=provider or stored['input_unit']!=expected_input
                or (expected_output is not None and stored['output_unit']!=expected_output)
                or packed(x)!=packed(numbers) or receipt['query_values_sha256']!=query_hash
                or receipt['result_values_sha256']!=output_hash):
            fail('EvaluationCorrespondence','An original source changed its coordinates, Units or result.')
        outer_fit=provider=='function.accepted_polynomial_v1'
        extrapolated=[]
        if outer_fit:
            flags=result['is_extrapolated']
            if flags.dtype!='bool' or flags.shape!=[len(numbers),1]:
                fail('EvaluationCorrespondence','The original fitted output lost its exact extrapolation flags.')
            extrapolated=[index for index,flag in enumerate(flags.values) if flag]
        row=dict(dataset_id=stored['id'],provider_id=provider, carrier_sha256=stored['carrier_sha256'],
                 definition_sha256=stored['definition_sha256'],source_profile_sha256=stored['source_profile_sha256'],
                 execution_profile_sha256=stored['execution_profile_sha256'],unit_context_sha256=stored['unit_context_sha256'],
                 revision_sha256=sha256(attrs['source']['revision'].encode()).hexdigest(),
                 values_sha256=output_hash, query_sha256=query_hash,
                 original_receipt_sha256=sha256(encoded(receipt)).hexdigest())
        entry=host.call('::GX::FunctionObject::_algebraOperand',child.admitted.token)
        raw=child.admitted['function_uint8'].values.tobytes()
        return y,stored['output_unit'],row,entry,raw,extrapolated
    finally:
        _end(host,child.admitted.token)


def evaluate(admitted, queries):
    x,budget=_query(admitted,queries)
    context,source=admitted.context,admitted.source
    host=context.host
    x_unit,y_unit=[row['type']['unit']['unit_id'] for row in source['symbols']]
    outer,inner=[node['attributes'] for node in source['definition']['nodes'][:2]]
    original=admitted['receipt']
    original_entry=host.call('::GX::FunctionObject::_algebraOperand',admitted.token)
    original_raw=admitted['function_uint8'].values.tobytes()
    cap=source['evaluation_policy']['budgets']['timeout_ms']
    deadline=context.started_at+min(cap,120000)/1000
    _end(host,admitted.token)
    middle,unit,inner_proof,inner_entry,inner_bytes,_=_source_stage(
        host,inner,queries,x,deadline,'function.quantity_real_ast_v1',x_unit)
    next_queries=NumericArray(middle,[len(x),1],dtype='float64')
    y,_,outer_proof,outer_entry,outer_bytes,extrapolated=_source_stage(
        host,outer,next_queries,middle,deadline,'function.accepted_polynomial_v1',unit,y_unit)
    fresh=read(host,None,original['dataset_id'],_stage_start(deadline),bridge_operation='evaluate_dataset_function')
    try:
        host.tcl.call('::GX::datasetAuthorityTransaction',host.session,
                      '::GX::FunctionObject::_checkSourceState',original_entry)
        if (fresh['function_uint8'].values.tobytes()!=original_raw
                or any(fresh['receipt'][field]!=original[field] for field in
                       ('dataset_revision','source_definition_sha256','profile_sha256','unit_context_sha256'))):
            fail('SourceChanged','The original nested Function changed during its source evaluations.')
        custody=CompositeCustody(fresh.context,budget,(outer_entry,inner_entry),(outer_bytes,inner_bytes))
        custody.check()
        receipt=dict(schema='gxtxt.nested-polynomial.evaluation.v1',registered_execution_performed=True,
                     source_definition_sha256=original['source_definition_sha256'],
                     profile_sha256=original.get('read_contract',original)['profile_sha256'],
                     unit_context_sha256=original['unit_context_sha256'], intermediate_unit=unit,
                     query_values_sha256=sha256(packed(x)).hexdigest(),
                     result_values_sha256=sha256(packed(y)).hexdigest(),
                     ordered_operand_receipts=[outer_proof,inner_proof],fit_extrapolated_positions=extrapolated)
        result=dict(schema='gxtxt.nested-polynomial.binary64-result.v1',coordinate_unit=x_unit,unit=y_unit,
                    xq=NumericArray(x,[len(x),1]),yq=NumericArray(y,[len(x),1]))
        evaluation=NestedEvaluation(custody,receipt,result,dict(xq=packed(x),yq=packed(y)))
        evaluation.admitted=fresh
        return evaluation
    except BaseException:
        _end(host,fresh.token)
        raise
