"""Complete function admission through the actual off-Tk Bridge Host.

The structural worker proves the selected declared arguments. The original Host owns
full C02/C03/Unit admission and the fixed Tcl provider owns the transaction.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from collections import namedtuple
from contextlib import contextmanager
from copy import copy
import hashlib
import importlib
import math
import os
from pathlib import Path
import re
import sys
import struct
import time

from gxtxt_script_bridge_server import ROOT, BridgeError, NumericArray, ResourceNumericArray
from gxtxt_retained_model_execution_v1 import ConstructedFunctionResult
from gxtxt_function_read_contract_v1 import qualified_finite_actor
from gxtxt_function_execution_v1 import function_context, carrier_provider, carrier_source
from gxtxt_mathematical_worker_v1 import identity
from gxtxt_python_source_observation_v1 import observations
from gxtxt_scientific_binary_v1 import DTYPES, open_buffer, write_buffer


def fail(code, message):
    raise BridgeError('GXTXT:MathematicalProvider:'+code, message)


@contextmanager
def owned_bytes(value):
    """Hold and requalify an original execution Resource, never a public path."""
    if (not isinstance(value, NumericArray) or value.dtype != 'uint8' or
            not 1 <= len(value.shape) <= 2 or
            any(type(n) is not int or n < 1 for n in value.shape) or
            len(value.shape) == 2 and min(value.shape) > 1 or
            not 1 <= math.prod(value.shape) <= 16777280):
        fail('Carrier', 'Function input requires a bounded original uint8 vector')
    scope = os.environ.get('GXTXT_BRIDGE_WORKSPACE')
    if not scope:
        fail('Ownership', 'No original Bridge execution Resource owner')
    root = Path(scope)
    temporary = None
    if isinstance(value, ResourceNumericArray):
        if value.root.resolve() != root.resolve():
            fail('Ownership', 'Function Resource belongs to another execution')
        descriptor = dict(value.descriptor)
    else:
        descriptor = write_buffer(root, value.values.reshape(value.shape, order='F'))
        temporary = root / descriptor['resource_id']
    fd = None
    try:
        fd, dtype, count = open_buffer(root, descriptor)
        before = identity(os.fstat(fd))
        if dtype != DTYPES['uint8'] or count != math.prod(value.shape):
            fail('Carrier', 'Function Resource type or count changed')
        raw = os.pread(fd, count, 0)
        digest = hashlib.sha256(raw).hexdigest()
        if len(raw) != count or identity(os.fstat(fd)) != before:
            fail('SourceChanged', 'Function Resource changed during capture')

        def check():
            other, other_type, other_count = open_buffer(root, descriptor)
            try:
                if (other_type != dtype or other_count != count or
                        identity(os.fstat(other)) != before or
                        identity(os.fstat(fd)) != before or
                        hashlib.sha256(os.pread(other, count, 0)).hexdigest() != digest):
                    fail('SourceChanged', 'The original function Resource changed')
            finally:
                os.close(other)

        yield raw, descriptor, check
    finally:
        if fd is not None:
            os.close(fd)
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def _tokens(host):
    return host.handles.setdefault('mathematical_function_preparations', set())


def _end(host, token):
    try:
        host.call('::GX::FunctionObject::_end', token)
    finally:
        _tokens(host).discard(token)


def _begin(context, purpose, dataset_id, raw, capability='', definition='', revision=''):
    host = context.host
    token = str(host.call('::GX::FunctionObject::_begin', purpose, host.session,
        capability, dataset_id, definition,
        dict(source_sha256=hashlib.sha256(raw).hexdigest(), source_size=len(raw),
             provider_id=context.provider),
        list(context.files), context.remaining_ms(), revision))
    _tokens(host).add(token)
    return token


def _adopt(host, token, receipt, metadata):
    # The Tcl transaction consumes these binding facts. The complete scientific
    # receipt, including undefined anchors of an empty index set, stays on the
    # typed public wire and is checked by the source owner.
    fields = ('carrier_sha256','carrier_byte_count','unit_context_sha256','profile_sha256','provider_id')
    host.call('::GX::FunctionObject::_adopt', token, {key:receipt[key] for key in fields}, metadata)


def _admit(context, raw, verify_with=None):
    """Use the selected original managed argument owner and drained proof."""
    import numpy as np
    source, arguments = context.decode_function(raw)
    state = NumericArray(np.frombuffer(arguments, dtype=np.uint8).copy(), [len(arguments), 1])
    with owned_bytes(state) as (_, descriptor, check):
        root = Path(os.environ['GXTXT_BRIDGE_WORKSPACE'])
        status = (root / descriptor['resource_id']).stat(follow_symlinks=False)
        control = dict(source_path=str(root / descriptor['resource_id']), source_size=len(arguments),
            source_sha256=hashlib.sha256(arguments).hexdigest(),
            source_version=[status.st_dev,status.st_ino,status.st_size,
                            int(status.st_mtime),int(status.st_ctime)])
        try:
            proof = context.prove_arguments(control)
        except BridgeError as error:
            if error.identifier == 'GXTXT:MathematicalProvider:timeout':
                fail('BudgetExceeded', 'Original managed function-state proof exceeded its budget')
            raise
        check()
        try:
            if verify_with is None:
                owner, receipt, metadata = context.admit_function(raw, source, arguments, proof)
            else:
                owner, receipt, metadata = context.admit_function(raw, source, arguments, proof, verify_with=verify_with)
        except ValueError as error:
            code = getattr(error, 'code', 'FunctionSource')
            if type(code) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,63}', code) is None:
                code = 'FunctionSource'
            fail(code, str(error))
        return owner, source, receipt, metadata, (arguments, proof)


class ReadFunctionResult(ConstructedFunctionResult):
    """Original uint8 return with the same read target held through encoding."""
    def __init__(self, context, owner, source, raw, receipt, token):
        super().__init__(context, owner, source, raw, receipt)
        self.token = token

    def validate_wire(self, encoded):
        try:
            super().validate_wire(encoded)
            self.context.host.call('::GX::FunctionObject::_check', self.token)
        finally:
            _end(self.context.host, self.token)


# Only installed provider descriptors can advertise these fixed host implementations.
AlgebraRule = namedtuple('AlgebraRule','addition publication live stored family precision')
MIXED_SUM_PROVIDER = 'function.quantity_pointwise_sum_v1'
NESTED_PROVIDER = 'function.quantity_nested_polynomial_v1'
PIECEWISE_ADD_PROVIDER = 'function.piecewise_real_v1'
ALGEBRA_RULES = {
    PIECEWISE_ADD_PROVIDER: AlgebraRule('piecewise_addition_v1','piecewise_addition_v1',
        'LivePiecewiseSum','StoredPiecewiseSum','gxtxt.family.scalar-piecewise',
        'exact_expression_composition'),
    NESTED_PROVIDER: AlgebraRule('nested_polynomial_function_v1','nested_polynomial_function_v1',
        'LiveNestedComposition','committed_referenced_composition',
        'gxtxt.family.quantity-nested-polynomial','exact_expression_composition'),
    MIXED_SUM_PROVIDER: AlgebraRule('pointwise_sum_function_v1',
        'pointwise_sum_function_v1', 'LiveReferencedSum', 'committed_referenced_sum',
        'gxtxt.family.quantity-pointwise-sum', 'exact_expression_composition'),
    'polynomial.scaled_binary64_v1': AlgebraRule('retained_polynomial_addition_v1',
        'retained_polynomial_publication_v1', 'PolynomialSum', 'CommittedPolynomialSum',
        'gxtxt.family.retained-polynomial', 'exact_on_stored_binary64'),
    'function.scalar_real_ast_v1': AlgebraRule('ast_pointwise_addition_v1',
        'ast_pointwise_addition_v1', 'AstSum', 'CommittedAstSum',
        'gxtxt.family.scalar-real-ast', 'exact_expression_composition'),
}


SCALAR_AST_PROVIDER = 'function.scalar_real_ast_v1'
SCALAR_DIFFERENCE = AlgebraRule('ast_pointwise_subtraction_v1',
    'ast_pointwise_subtraction_v1', 'AstDifference', 'CommittedAstDifference',
    'gxtxt.family.scalar-real-ast', 'exact_expression_composition')


SCALAR_PRODUCT = AlgebraRule('ast_pointwise_multiply_v1',
    'ast_pointwise_multiply_v1', 'AstProduct', 'CommittedAstProduct',
    'gxtxt.family.scalar-real-ast', 'exact_expression_composition')
SCALAR_QUOTIENT = AlgebraRule('ast_scalar_quotient_v1',
    'ast_scalar_quotient_v1', 'ScalarQuotient', 'StoredScalarQuotient',
    'gxtxt.family.scalar-real-ast', 'exact_expression_composition')
SCALAR_POWER = AlgebraRule('ast_scalar_integer_power_v1',
    'ast_scalar_integer_power_v1', 'ScalarIntegerPower', 'StoredScalarIntegerPower',
    'gxtxt.family.scalar-real-ast', 'exact_expression_composition')
SCALAR_COMPOSITION = AlgebraRule('ast_scalar_composition_v1',
    'ast_scalar_composition_v1', 'ScalarComposition', 'StoredScalarComposition',
    'gxtxt.family.scalar-real-ast', 'exact_expression_composition')
FINITE_PROVIDER = 'function.finite_sum_v1'
FINITE_ALGEBRA = tuple(AlgebraRule('finite_family_algebra_v1','finite_family_algebra_v1',mode,'stored',
    'gxtxt.family.finite-polynomial-sum','exact_expression_composition') for mode in ('combine','scale','reindex'))
LEXICAL_ALGEBRA = {
    provider: tuple(AlgebraRule('ast_lexical_algebra_v1', 'ast_lexical_algebra_v1', mode, 'stored',
        family, 'exact_expression_composition') for mode in ('rename', 'substitute'))
    for provider, family in ((SCALAR_AST_PROVIDER, 'gxtxt.family.scalar-real-ast'),
                             (FINITE_PROVIDER, 'gxtxt.family.finite-polynomial-sum'))
}
PIECEWISE_TRANSFORMS = tuple(AlgebraRule('piecewise_product_scale_v1','piecewise_product_scale_v1',
    mode,'stored','gxtxt.family.scalar-piecewise','exact_expression_composition')
    for mode in ('multiply','scale'))
PARAMETERIZED_TRANSFORMS = (*FINITE_ALGEBRA, *PIECEWISE_TRANSFORMS)
LEXICAL_RULES = tuple(rule for rules in LEXICAL_ALGEBRA.values() for rule in rules)
ALGEBRA_LABELS = {
    SCALAR_COMPOSITION: 'Compose Functions (left after right)',
    SCALAR_QUOTIENT: 'Divide Functions',
    SCALAR_POWER: 'Raise Function to Integer Power',
    SCALAR_DIFFERENCE: 'Subtract Functions',
    SCALAR_PRODUCT: 'Multiply Functions',
}


def _algebra_rules(provider):
    primary = ALGEBRA_RULES.get(provider)
    lexical = LEXICAL_ALGEBRA.get(provider, ())
    if provider == FINITE_PROVIDER:
        return (*FINITE_ALGEBRA, *lexical)
    if provider == PIECEWISE_ADD_PROVIDER:
        return (primary, *PIECEWISE_TRANSFORMS)
    if provider == SCALAR_AST_PROVIDER:
        return primary, SCALAR_DIFFERENCE, SCALAR_PRODUCT, SCALAR_QUOTIENT, SCALAR_POWER, SCALAR_COMPOSITION, *lexical
    return (primary,) if primary else ()


def _publication_owners(provider):
    return tuple((rule,_math_module(rule.publication)) for rule in _algebra_rules(provider))


def _publication_references(publications, source):
    for rule,module in publications:
        references = (module.operand_references(source,rule.live) if rule in (*PARAMETERIZED_TRANSFORMS, *LEXICAL_RULES)
                      else module.operand_references(source))
        if references is not None:
            return rule, module, references
    return None, None, None


def publish_workspace_function(host, constructed, provider, reference, dataset_id):
    """Delegate the constructed carrier through the registered publication owner."""
    from gxtxt_retained_model_execution_v1 import ConstructedFunctionResult

    if (getattr(host, '_registered_call', None) != ('MATHEMATICS_EXPLORER_API_v1', 'publishFunctionDataset')
            or type(constructed) is not ConstructedFunctionResult
            or constructed.context.provider != provider
            or hasattr(host, '_workspace_publication_source')):
        fail('Ownership', 'Workspace publication requires the original registered declaration construction')
    host._workspace_publication_source = (provider, constructed.digest, reference)
    try:
        return host.invoke_registered('MATHEMATICAL_MODEL_PROVIDER_API_v1','publish_function',
                                      [provider, constructed['function_uint8'], {'dataset_id':dataset_id}])
    finally:
        del host._workspace_publication_source


def publish(host, provider, value, options, started_at):
    if type(options) is not dict:
        fail('Input', 'Function publication requires bounded logical Dataset options')
    capability = host.dataset_private_context()['capability']
    prepared = host.as_dict(host.call('::GX::FunctionObject::_definition', host.session, capability, options))
    definition = host.as_dict(prepared['definition'])
    with owned_bytes(value) as (raw, descriptor, check):
        publications = _publication_owners(provider)
        rule,publication,refs = _publication_references(publications,carrier_source(raw)) if publications else (None,None,None)
        verify_with = None
        if refs is None:
            context = function_context(host, provider, started_at, bridge_operation='publish_function')
        else:
            ids = [ref['id'] for ref in refs]
            if definition['dataset_id'] in ids:
                fail('Target', 'A published Algebra result needs a Dataset distinct from its operands')
            module = _math_module(rule.addition)
            context, entries, inputs = _algebra_inputs(host, provider, ids, module, rule, started_at, 'publish_function')
            _module_current(context, publication)
            if refs != [item[2] for item in inputs]:
                fail('OperandSource', 'A source Dataset differs from the captured Algebra operands')
            def verify_with(owner, source):
                if rule in LEXICAL_RULES:
                    return module.live(owner, inputs, rule.live, module.stored_options(source, rule.live))
                if rule in PARAMETERIZED_TRANSFORMS:
                    return _parameterized_live(module, owner, inputs, rule, module.stored_options(source,rule.live))
                if provider == PIECEWISE_ADD_PROVIDER:
                    return _math_module('piecewise_product_scale_v1').continued_addition(owner, inputs)
                return getattr(module, rule.live)(owner, inputs)
        token = _begin(context, 'publish', definition['dataset_id'], raw, capability,
                       prepared['definition'], prepared['expected_revision'])
        try:
            _, _, proof, metadata, _ = _admit(context, raw, verify_with)
            check()
            context.assert_current()
            _adopt(host, token, proof, metadata)
            workspace = getattr(host, '_workspace_publication_source', None)
            if workspace is not None:
                workspace_provider, digest, reference = workspace
                if (provider != workspace_provider or proof['carrier_sha256'] != digest
                        or refs is not None or options.get('replace_owned')):
                    fail('WorkspaceSource', 'The admitted Function differs from the original Workspace construction')
                host.call('::GX::FunctionObject::_bindPublicationWorkspace', token, reference)
            if context.provider in ('function.fourier_partial_sum_v1','function.accepted_polynomial_v1','function.accepted_pchip_v1',
                                    'function.accepted_exponential_v1','function.accepted_callback_descriptor_v1'):
                context.bind_publication(token)
            if refs is not None:
                host.tcl.call('::GX::FunctionObject::_bindPublicationOperands', token, tuple(entries),
                              tuple(item[3] for item in inputs))
            resource = dict(descriptor)
            resource.update(resource_root=os.environ['GXTXT_BRIDGE_WORKSPACE'],
                            shape=';'.join(map(str,descriptor['shape'])))
            result = host.as_dict(host.call('::GX::FunctionObject::_publish', token,
                {'__gxtxt_binary_resource':1, 'shape':resource['shape'], 'resource':resource}))
            # Finalize has committed. Do not retroactively abort/refuse a
            # successful transaction merely because its deadline now expires.
            result.pop('path', None)
            return host.record_publications(result)
        finally:
            _end(host, token)


def read(host, provider, dataset_id, started_at, *, bridge_operation=None):
    if bridge_operation not in (None, 'evaluate_dataset_function', 'evaluate_dataset_function_tangent', 'evaluate_dataset_function_derivative',
                                'evaluate_dataset_terms', 'sample_surface_dataset', 'sample_static_triode_dataset', 'study_static_triode_parameters', 'study_accepted_polynomial', 'study_accepted_polynomial_intersections',
                                'inspect_dataset_function', 'apply_algebra_operation', 'publish_function') or (bridge_operation and provider is not None):
        fail('OperationUnavailable', 'The Function read has no fixed adapter for this operation')
    if type(dataset_id) is not str or not 1 <= len(dataset_id) <= 128:
        fail('Input', 'Choose a canonical function Dataset identity')
    publications = _publication_owners(provider)
    context = function_context(host, provider, started_at,bridge_operation='read_function') if provider is not None else None
    captured = host.as_dict(host.call('::GX::FunctionObject::_captureRead', host.session, dataset_id))
    raw = captured['bytes']
    if type(raw) is not bytes:
        fail('Carrier', 'Original Dataset capture did not retain native bytes')
    if context is None:
        # The native body supplies only an installed lookup identity. Complete
        # source, Unit and rule admission still precedes every canonical read.
        selected = carrier_provider(raw)
        if bridge_operation == 'evaluate_dataset_function_tangent' and selected != 'function.accepted_polynomial_v1':
            fail('OperationUnavailable', 'Model tangents require a stored accepted linear or polynomial fit.')
        if bridge_operation == 'evaluate_dataset_function_derivative' and selected != 'function.piecewise_real_v1':
            fail('OperationUnavailable', 'Ordinary first derivatives require a stored piecewise Function with a derivative declaration.')
        publications = _publication_owners(selected)
        context = function_context(host, selected, started_at, bridge_operation=bridge_operation or 'read_dataset_function')
    if bridge_operation == 'publish_function':
        context.canonical_operand_read = True
    verify_with = None
    rule,publication,refs = _publication_references(publications,carrier_source(raw)) if publications else (None,None,None)
    if refs is not None:
        _module_current(context, publication)
        stored = publication.Stored if rule in PIECEWISE_TRANSFORMS else getattr(publication, rule.stored)
        if rule in (*PARAMETERIZED_TRANSFORMS, *LEXICAL_RULES):
            def verify_with(owner, source):
                return stored(owner,source,rule.live)
        elif context.provider == 'polynomial.scaled_binary64_v1':
            def verify_with(owner, source):
                # decode_function selects the registered archived backend inside _admit.
                contract = getattr(context, 'read_contract', None)
                backend = contract['backend'] if contract is not None else None
                return stored(owner, source, historical_backend=backend)
        else:
            verify_with = stored
    token = _begin(context, 'read', dataset_id, raw, revision=captured['revision'])
    try:
        owner, source, proof, metadata, preparation = _admit(context, raw, verify_with)
        context.assert_current()
        _adopt(host, token, proof, metadata)
        admitted = host.call('::GX::FunctionObject::_read', token)
        if type(admitted) is not bytes or admitted != raw:
            fail('SourceChanged', 'Original admitted Dataset read differs from its first capture')
        proof.update(metadata)
        proof.update(mathematical_dataset_admission=True, dataset_id=dataset_id,
                     dataset_revision=context._text(captured['revision']))
        if (hasattr(context, 'read_unit_authority') and context.read_unit_authority is not context.unit_authority):
            proof['source_unit_context_sha256'] = source['unit_context']['fingerprint_sha256']
        policy = source['evaluation_policy']
        proof['sample_evaluation_available'] = bool(
            'evaluate' in policy['operations'] and policy['precision_intent'] == 'binary64'
            and ((context.provider == 'polynomial.scaled_binary64_v1' and context.registration['provider_enabled'])
                 or (context.provider == NESTED_PROVIDER and context.owner.sampling_declared
                     and host.tcl.getboolean(host.call('::GX::moduleIsEnabled','math.numeric')))
                 or (context.provider in ('function.finite_sum_v1','function.functional_series_v1','function.piecewise_real_v1','function.quantity_real_ast_v1',MIXED_SUM_PROVIDER) and hasattr(context,'finite_backend_sha256')
                     and qualified_finite_actor(context, source) is not None
                     and host.tcl.getboolean(host.call('::GX::moduleIsEnabled','math.numeric')))))
        if context.provider == 'function.fourier_partial_sum_v1':
            proof['sample_evaluation_available'] = bool(
                policy['operations'] == ['evaluate'] and policy['precision_intent'] == 'binary64'
                and host.tcl.getboolean(host.call('::GX::moduleIsEnabled','math.numeric')))
        if context.provider in ('function.accepted_polynomial_v1', 'function.accepted_pchip_v1', 'function.accepted_exponential_v1'):
            proof['sample_evaluation_available'] = bool(
                policy['operations'] == ['evaluate'] and policy['precision_intent'] == 'binary64'
                and host.tcl.getboolean(host.call('::GX::moduleIsEnabled','math.numeric')))
        if context.provider == 'function.accepted_callback_descriptor_v1':
            proof['evaluation_unavailable_reason'] = owner.refusal(source)
        if context.provider == 'function.koren_static_6bx7_v1':
            proof['static_triode_sampling_available'] = bool(
                policy['operations'] == ['evaluate'] and policy['precision_intent'] == 'binary64'
                and host.tcl.getboolean(host.call('::GX::moduleIsEnabled','math.numeric')))
            proof['static_triode_parameter_study_available'] = bool(
                proof['static_triode_sampling_available'] and context.study_registration() is not None)
        if context.provider == 'function.piecewise_real_v1' and 'ordinary_first_derivative' in policy['operations']:
            proof['ordinary_first_derivative_available'] = bool(
                owner.semantics.derivative_declared and proof['sample_evaluation_available'])
        if context.provider == 'function.piecewise_real_v1' and 'bounded_piecewise_extrema' in policy['operations']:
            proof['bounded_piecewise_extrema_available'] = bool(
                owner.semantics.extrema_declared and proof['sample_evaluation_available']
                and host.tcl.getboolean(host.call('::GX::moduleIsEnabled', 'viewer.mathematics_explorer')))
        if context.provider == PIECEWISE_ADD_PROVIDER:
            addition = _math_module('piecewise_addition_v1')
            _module_current(context, addition)
            transforms = _math_module('piecewise_product_scale_v1')
            _module_current(context, transforms)
            current = proof['sample_evaluation_available'] and addition.eligible(
                source, context.owner.binding['manifest_sha256'])
            proof['piecewise_product_scale_available'] = bool(current)
            proof['piecewise_addition_available'] = bool(current or (
                proof['sample_evaluation_available']
                and addition.eligible(source, transforms.QUALIFIED_ADDITION_MANIFEST)))
        result = ReadFunctionResult(context, owner, source, admitted, proof, token)
        if bridge_operation == 'evaluate_dataset_function':
            result.preparation = preparation
        return result
    except BaseException:
        _end(host, token)
        raise


class EvaluatedDatasetResult(dict):
    """Hold the canonical read until the provider has checked its actual result wire."""
    def __init__(self, admitted, dataset, evaluation):
        super().__init__(dataset=dataset, evaluation=evaluation)
        self.admitted = admitted

    def validate_wire(self, encoded):
        from gxtxt_script_bridge_server import encode_value
        fields = encoded.get('fields', {})
        if (set(encoded) != {'kind', 'fields'} or encoded['kind'] != 'struct'
                or set(fields) != {'dataset', 'evaluation'} or fields['dataset'] != encode_value(self['dataset'])):
            fail('Protocol', 'Stored evaluation lost its original Dataset receipt')
        self['evaluation'].validate_wire(fields['evaluation'])
        context = self.admitted.context
        context.host.call('::GX::FunctionObject::_check', self.admitted.token)
        context.remaining_ms()


def evaluate_dataset(host, dataset_id, queries, started_at, *, operand_node=None, tangent=False, derivative=False, term_selection=None):
    """Evaluate the authenticated numeric state selected by a canonical Dataset ID."""
    operation = 'evaluate_dataset_function_tangent' if tangent else 'evaluate_dataset_function'
    if derivative:
        operation = 'evaluate_dataset_function_derivative'
    if term_selection is not None:
        operation = 'evaluate_dataset_terms'
    admitted = read(host, None, dataset_id, started_at, bridge_operation=operation)
    return evaluate_admitted_dataset(admitted, queries, operand_node=operand_node, tangent=tangent,
                                     derivative=derivative, term_selection=term_selection)


def evaluate_admitted_dataset(admitted, queries, *, operand_node=None, tangent=False, derivative=False, term_selection=None):
    """Evaluate the already admitted Dataset through its original registered Numeric owner."""
    context = admitted.context
    host = context.host
    dataset_id = admitted['receipt']['dataset_id']
    started_at = context.started_at
    try:
        source = admitted.source
        if term_selection is not None and context.provider not in ('function.finite_sum_v1','function.functional_series_v1'):
            fail('OperationUnavailable', 'Selected terms require an eligible finite Function or geometric prefix')
        if derivative and not admitted['receipt'].get('ordinary_first_derivative_available', False):
            fail('OperationUnavailable', 'This Function has no available, source-authorized ordinary first derivative.')
        if operand_node is not None:
            ref = operand_node['source']
            receipt = admitted['receipt']
            portable = context._text(host.call('::GX::_datasetRevisionPortableFromToken', receipt['dataset_revision']))
            if (context.provider not in ('function.accepted_polynomial_v1','function.quantity_real_ast_v1')
                    or receipt['dataset_id'] != ref['id'] or receipt['carrier_sha256'] != ref['content_sha256']
                    or receipt['source_definition_sha256'] != operand_node['source_definition_sha256']
                    or portable != ref['revision']
                    or source['definition']['output_symbol_ids'] != [operand_node['output_symbol_id']]):
                fail('OperandSource', 'A referenced operand differs from the saved Function, revision or scientific output.')
        if context.provider == 'function.accepted_callback_descriptor_v1':
            fail('DependencyUnavailable',admitted['receipt']['evaluation_unavailable_reason'])
        policy = source['evaluation_policy']
        if 'evaluate' not in policy['operations'] or policy['precision_intent'] != 'binary64':
            fail('EvaluationPolicy', 'This Function has no declared binary64 evaluation permission')
        if context.provider not in ('function.finite_sum_v1','function.functional_series_v1','function.piecewise_real_v1','polynomial.scaled_binary64_v1','function.fourier_partial_sum_v1','function.accepted_polynomial_v1','function.accepted_pchip_v1','function.accepted_exponential_v1','function.quantity_real_ast_v1',MIXED_SUM_PROVIDER,NESTED_PROVIDER):
            fail('OperationUnavailable', 'This provider has no registered stored Function evaluator')
        budgets = policy['budgets']
        if len(queries.values) > budgets['max_samples']:
            fail('EvaluationBudget', 'The query exceeds the stored Function sample allowance')
        context.deadline = min(context.deadline, started_at + budgets['timeout_ms'] / 1000.)
        receipt = admitted['receipt']
        revision = context._text(host.call('::GX::datasetRevisionPortableToken', dataset_id, host.session))
        host.call('::GX::FunctionObject::_check', admitted.token)
        if context.provider in ('function.accepted_polynomial_v1', 'function.accepted_pchip_v1', 'function.accepted_exponential_v1'):
            from gxtxt_accepted_polynomial_evaluation_v1 import evaluate
            evaluation = evaluate(admitted, queries, tangent=tangent)
            input_unit = evaluation['result']['coordinate_unit']
            output_unit = evaluation['result']['unit']
            compatibility = {'function.accepted_pchip_v1':'verified_saved_accepted_pchip_actor',
                             'function.accepted_exponential_v1':'verified_saved_accepted_exponential_actor',
                             'function.accepted_polynomial_v1':'verified_saved_accepted_polynomial_actor'}[context.provider]
        elif context.provider == NESTED_PROVIDER:
            from gxtxt_nested_polynomial_evaluation_v1 import evaluate
            evaluation = evaluate(admitted, queries)
            admitted = evaluation.admitted
            context = admitted.context
            input_unit = evaluation['result']['coordinate_unit']
            output_unit = evaluation['result']['unit']
            compatibility = 'verified_original_nested_operand_actors'
        elif context.provider == 'function.fourier_partial_sum_v1':
            from gxtxt_fourier_evaluation_v1 import evaluate
            evaluation = evaluate(admitted, queries)
            input_unit = evaluation['result']['coordinate_unit']
            output_unit = evaluation['result']['unit']
            compatibility = 'verified_saved_fourier_model'
        elif context.provider in ('function.finite_sum_v1','function.functional_series_v1','function.piecewise_real_v1','function.quantity_real_ast_v1',MIXED_SUM_PROVIDER):
            if term_selection is None:
                evaluation = context.evaluate_finite(admitted, queries)
            else:
                evaluation = context.evaluate_finite(admitted, queries, term_selection=term_selection)
            if context.provider == MIXED_SUM_PROVIDER:
                admitted = evaluation.admitted
                context = admitted.context
            input_unit = evaluation['result']['coordinate_unit']
            output_unit = evaluation['result']['unit']
            compatibility = {'function.functional_series_v1':'verified_saved_prefix_actor',
                             'function.piecewise_real_v1':'verified_saved_piecewise_actor',
                             'function.quantity_real_ast_v1':'verified_saved_quantity_expression_actor',
                             MIXED_SUM_PROVIDER:'verified_saved_pointwise_sum_actor',
                             'function.finite_sum_v1':'verified_saved_finite_actor'}[context.provider]
        else:
            try:
                admitted.owner.check_queries(source, [
                    dict(kind='binary64', bits=struct.pack('>d', float(value)).hex()) for value in queries.values])
            except ValueError as error:
                fail(getattr(error, 'code', 'QueryDomain'), str(error))
            arguments, proof = admitted.preparation
            authority = admitted.owner.authority
            input_unit = output_unit = authority.unit(admitted.owner.unit)
            if authority is not context.unit_authority:
                original, installed = ([r['original_definition'] for r in owner.export_source_context()['definitions']
                                        if r['unit_id'] == input_unit]
                                       for owner in (authority, context.unit_authority))
                if (input_unit != '1' or len(original) != 1 or original != installed or
                        authority.power(input_unit, 1, 1) != context.unit_authority.power(input_unit, 1, 1)):
                    fail('ExecutionContract', 'The installed polynomial actor changes the saved dimensionless Unit')
            evaluation = context.evaluate(arguments, queries, proof, stored=True)
            compatibility = 'verified_saved_polynomial_actor'
        dataset = dict(id=receipt['dataset_id'], revision=revision,
                       instance_id=source['identity']['instance_id'],
                       scientific_revision=source['identity']['scientific_revision'],
                       source_profile_sha256=evaluation['receipt']['profile_sha256'],
                       execution_profile_sha256=hashlib.sha256(context.profile_bytes).hexdigest(),
                       actor_compatibility=(compatibility if hasattr(context, 'read_contract')
                                            else 'current_installed_profile'),
                       provider_id=context.provider, manifest_sha256=source['provider']['manifest_sha256'],
                       carrier_sha256=receipt['carrier_sha256'], definition_sha256=receipt['source_definition_sha256'],
                       unit_context_sha256=receipt['unit_context_sha256'], mathematical_dataset_admission=True,
                       input_unit=input_unit, output_unit=output_unit)
        if (context.provider in ('function.piecewise_real_v1', 'function.functional_series_v1',
                                 'function.finite_sum_v1', 'polynomial.scaled_binary64_v1')
                and 'source_unit_context_sha256' in receipt):
            dataset['source_unit_context_sha256'] = receipt['source_unit_context_sha256']
        if context.provider == 'polynomial.scaled_binary64_v1' and hasattr(context, 'read_contract'):
            dataset['source_backend_sha256'] = context.read_contract['reference']['backend_sha256']
            dataset['execution_backend_sha256'] = context.backend_sha256
        if derivative:
            transition = getattr(context, 'read_contract', {}).get('piecewise_derivative_runtime_transition')
            if transition is not None:
                dataset['source_profile_sha256'] = context.read_contract['reference']['profile_sha256']
                dataset['source_derivative_backend_sha256'] = transition['previous_sha256']
                dataset['execution_derivative_backend_sha256'] = transition['current_sha256']
        host.call('::GX::FunctionObject::_check', admitted.token)
        return EvaluatedDatasetResult(admitted, dataset, evaluation)
    except BaseException:
        _end(host, admitted.token)
        raise


def _math_module(name):
    """Load a fixed CORE module before the original context captures its sources."""
    if name not in ('function_logical_inspection_v1', 'retained_polynomial_addition_v1', 'retained_polynomial_publication_v1', 'ast_pointwise_addition_v1', 'ast_pointwise_subtraction_v1', 'ast_pointwise_multiply_v1',
                    'ast_scalar_quotient_v1', 'ast_scalar_integer_power_v1', 'ast_scalar_composition_v1', 'pointwise_sum_function_v1',
                    'finite_family_algebra_v1', 'ast_lexical_algebra_v1', 'nested_polynomial_function_v1', 'piecewise_addition_v1', 'piecewise_product_scale_v1'):
        fail('Unavailable', 'Unknown mathematical implementation')
    directory = ROOT/'core/mathematics'
    current = sys.modules.get(name)
    if current is not None and Path(current.__file__).resolve() != directory/(name+'.py'):
        fail('Unavailable', 'The logical Function projector has a foreign loaded owner')
    sys.path.insert(0, str(directory))
    try:
        module = importlib.import_module(name)
    finally:
        sys.path.remove(str(directory))
    if Path(module.__file__).resolve() != directory/(name+'.py'):
        fail('Unavailable', 'The logical Function projector is not the fixed CORE owner')
    return module


def _module_current(context, projector):
    """Inspection requires its actual held module, not a same-path import name."""
    name = projector.__name__
    path = str(ROOT/'core/mathematics'/(name+'.py'))
    record = context.python_sources.get(name)
    captured = context.files.get(path)
    if record is None or captured is None:
        fail('PythonSourceUnavailable', 'Logical inspection lacks its original held projector observation')
    if (observations().get(name) != record or not record['cached_owner_current']
            or record['module_identity'] != id(projector) or record['path'] != path
            or record['physical_version'] != captured[0] or record['sha256'] != captured[1]):
        fail('PythonSourceChanged', 'Logical inspection projector differs from its held installed owner')


class LogicalFunctionResult(dict):
    """A data-only projection, retaining the original read through wire checks."""
    def __init__(self, admitted, raw, schema, projector):
        import numpy as np
        self.admitted = admitted
        self.projector = projector
        self.count, self.digest = len(raw), hashlib.sha256(raw).hexdigest()
        receipt = dict(admitted['receipt'])
        receipt.update(logical_schema=schema, logical_byte_count=self.count,
                       logical_sha256=self.digest, projection_only=True,
                       evaluation_performed=False)
        super().__init__(receipt=receipt, logical_uint8=NumericArray(
            np.frombuffer(raw, dtype=np.uint8).copy(), [self.count, 1]))

    def validate_wire(self, encoded):
        from gxtxt_script_bridge_server import encode_value
        admitted = self.admitted
        context = admitted.context
        try:
            context.assert_current()
            _module_current(admitted.context, self.projector)
            admitted.owner.validate(admitted.source)
            context.host.call('::GX::FunctionObject::_check', admitted.token)
            if (type(encoded) is not dict or set(encoded) != {'kind', 'fields'}
                    or encoded['kind'] != 'struct'
                    or set(encoded['fields']) != {'receipt', 'logical_uint8'}
                    or encoded['fields']['receipt'] != encode_value(self['receipt'])):
                fail('Protocol', 'Logical inspection lost its exact original read receipt')
            wire = encoded['fields']['logical_uint8']
            if (type(wire) is not dict or set(wire) != {'kind', 'shape', 'array_id', 'binary'}
                    or wire['kind'] != 'numeric_array' or wire['shape'] != [self.count, 1]
                    or wire['binary'].get('version') != 2
                    or wire['binary'].get('shape') != wire['shape']):
                fail('Protocol', 'Logical inspection requires an original owned uint8 result')
            scope = os.environ.get('GXTXT_BRIDGE_WORKSPACE')
            if not scope:
                fail('Ownership', 'Logical inspection has no original execution Resource owner')
            fd, dtype, count = open_buffer(scope, wire['binary'])
            try:
                before = identity(os.fstat(fd))
                if dtype != DTYPES['uint8'] or count != self.count:
                    fail('Protocol', 'Logical inspection Resource type or count changed')
                raw = os.pread(fd, count, 0)
                if (len(raw) != count or hashlib.sha256(raw).hexdigest() != self.digest
                        or identity(os.fstat(fd)) != before):
                    fail('SourceChanged', 'Logical inspection changed during result encoding')
            finally:
                os.close(fd)
            context.assert_current()
            _module_current(admitted.context, self.projector)
            context.host.call('::GX::FunctionObject::_check', admitted.token)
        finally:
            _end(context.host, admitted.token)


def inspect_dataset(host, dataset_id, started_at):
    projector = _math_module('function_logical_inspection_v1')
    admitted = read(host, None, dataset_id, started_at,
                    bridge_operation='inspect_dataset_function')
    try:
        _module_current(admitted.context, projector)
        try:
            raw = projector.project(admitted.source, admitted['receipt'], admitted.owner, admitted.context)
        except ValueError as error:
            code = getattr(error, 'code', 'InspectionUnavailable')
            if type(code) is not str or re.fullmatch('[A-Za-z][A-Za-z0-9_]{0,63}', code) is None:
                code = 'InspectionUnavailable'
            fail(code, str(error))
        admitted.context.assert_current()
        _module_current(admitted.context, projector)
        host.call('::GX::FunctionObject::_check', admitted.token)
        return LogicalFunctionResult(admitted, raw, projector.SCHEMA, projector)
    except BaseException:
        _end(host, admitted.token)
        raise


def cleanup(host):
    for token in tuple(_tokens(host)):
        _end(host, token)


def _algebra_descriptor(context, module, rule):
    declaration = context.host.as_dict(context.discovery['declaration'])
    registered = context.host.tcl.splitlist(declaration.get('algebra_operations', ''))
    if rule in (*PARAMETERIZED_TRANSFORMS, *LEXICAL_RULES):
        operation, operands = module.OPERATIONS[rule.live]
        label = {'combine':'Combine Corresponding Terms','scale':'Scale Terms','reindex':'Reindex Terms',
                 'multiply':'Multiply Functions', 'rename':'Rename Symbol','substitute':'Substitute Coordinate'}[rule.live]
        if rule in PIECEWISE_TRANSFORMS and rule.live == 'scale':
            label = 'Scale Function'
    else:
        operation, operands = module.OPERATION, ('left','right')
        label = ('Compose Fitter after Mathematics' if context.provider == NESTED_PROVIDER
                 else ALGEBRA_LABELS.get(rule, 'Add Functions'))
    if operation not in registered:
        return []
    _module_current(context, module)
    return [dict(operation_id=operation, version='1.0.0', label=label,
                 operands=list(operands), result_family=rule.family,
                 classification='exact_identity', precision=rule.precision,
                 maximum_wall_ms=90000, maximum_stage_ms=30000)]


def algebra_operations(host, provider, started_at):
    if type(provider) is not str:
        fail('ProviderIdentity', 'Choose an installed Function provider identity')
    installed = [(rule,_math_module(rule.addition)) for rule in _algebra_rules(provider)]
    context = function_context(host, provider, started_at, bridge_operation='list_algebra_operations')
    descriptors = [item for rule,module in installed for item in _algebra_descriptor(context,module,rule)]
    context.assert_current()
    return dict(provider_id=provider, operations=descriptors)


def _stage_start(deadline):
    # Each read and the output stage retain the original installed maximum.
    now = time.monotonic()
    if now >= deadline:
        fail('BudgetExceeded', 'The composite Algebra operation exceeded its wall-time budget')
    return min(now, deadline - 30.0)


def _check_operand_context(prior, current):
    # The read has finished. Check its evidence against the fresh output
    # context without extending the lifetime of any read preparation.
    if type(prior) is not type(current):
        fail('SourceChanged', 'The admitted operand changed Function provider family')
    names = ('discovery_text', 'unit_context', 'bridge_registration', 'host_runtime_sha256',
             'profile_bytes', 'backend_sha256')
    if prior.provider == 'polynomial.scaled_binary64_v1':
        names += ('registration', 'loaded_surfaces', 'command', 'command_path', 'path_environment',
                  'configured_command')
    for name in names:
        if getattr(prior, name) != getattr(current, name):
            fail('SourceChanged', 'A source Function provider, Unit or runtime observation changed')
    if any(current.python_sources.get(key) != value for key, value in prior.python_sources.items()):
        fail('PythonSourceChanged', 'An operand scientific owner changed after its read')
    for path, (version, digest, maximum) in prior.files.items():
        if path not in current.files:
            current._file(Path(path), maximum, digest)
        if current.files[path][:2] != (version, digest):
            fail('SourceChanged', 'An operand dependency changed after its read')


class AlgebraResult(ConstructedFunctionResult):
    """The output stage owns the result through its actual Bridge wire."""
    def __init__(self, context, entries, inputs, module, verifier, source, raw, receipt):
        super().__init__(context, verifier, source, raw, receipt)
        self.entries = tuple(entries)
        self.carriers = tuple(item[3] for item in inputs)
        self.module = module

    def validate_wire(self, encoded):
        super().validate_wire(encoded)
        _module_current(self.context, self.module)
        host = self.context.host
        # The canonical recapture compares Tcl bytearrays with the admitted bytes.
        host.tcl.call('::GX::datasetAuthorityTransaction', host.session,
                      '::GX::FunctionObject::_checkAlgebraOperands', host.session, self.entries, self.carriers)
        self.context.remaining_ms()


def _algebra_inputs(host, provider, ids, module, rule, started_at, bridge_operation):
    deadline = started_at + 90.0
    entries, inputs, contexts = [], [], []
    for index, dataset_id in enumerate(ids):
        item = read(host, None, dataset_id, _stage_start(deadline), bridge_operation=bridge_operation)
        try:
            if provider in (MIXED_SUM_PROVIDER, NESTED_PROVIDER):
                if item.context.provider not in module.OPERAND_PROVIDERS:
                    fail('OperandFamily', 'Select an admitted accepted fit and a declared physical Function')
            elif rule in LEXICAL_RULES:
                expected = provider if index == 0 else SCALAR_AST_PROVIDER
                if item.context.provider != expected or (index == 0 and not _algebra_descriptor(item.context, module, rule)):
                    fail('OperandFamily', 'Choose the source Function and an original scalar AST replacement')
            elif item.context.provider != provider or not _algebra_descriptor(item.context, module, rule):
                fail('OperandFamily', 'Both Dataset operands must support the selected Algebra operation')
            if provider == PIECEWISE_ADD_PROVIDER:
                field = ('piecewise_product_scale_available' if rule in PIECEWISE_TRANSFORMS else 'piecewise_addition_available')
                if item['receipt'].get(field) is not True:
                    fail('OperandQualification', 'Choose a piecewise Function admitted for this operation.')
            dataset_id = item['receipt']['dataset_id']
            entry = host.call('::GX::FunctionObject::_algebraOperand', item.token)
            revision = item['receipt']['dataset_revision']
            portable = item.context._text(host.call('::GX::_datasetRevisionPortableFromToken', revision))
            ref = dict(kind='canonical_dataset', id=dataset_id, revision=portable,
                       content_sha256=item['receipt']['carrier_sha256'])
            entries.append(entry)
            operand = (item.owner, item.source, ref, item['function_uint8'].values.tobytes())
            inputs.append((*operand,item['receipt']) if provider in (MIXED_SUM_PROVIDER, NESTED_PROVIDER) else operand)
            contexts.append(item.context)
        finally:
            _end(host, item.token)
    context = function_context(host, provider, _stage_start(deadline), bridge_operation=bridge_operation)
    if not _algebra_descriptor(context, module, rule):
        fail('OperationUnavailable', 'The declared Algebra operation changed before output')
    if provider in (MIXED_SUM_PROVIDER, NESTED_PROVIDER):
        if {prior.provider for prior in contexts} != module.OPERAND_PROVIDERS:
            fail('OperandFamily', 'Choose exactly one Function from each supported source producer')
        if provider == MIXED_SUM_PROVIDER and any(prior.unit_context != context.unit_context for prior in contexts):
            fail('SourceChanged', 'The operands differ in their original installed Unit context')
        for prior in contexts:
            if provider == NESTED_PROVIDER:
                # The original reads have closed. Check their held evidence
                # within the output stage, without renewing either read token.
                verification = copy(prior)
                verification.deadline = context.deadline
                verification.assert_current()
            else:
                prior.assert_current()
    elif rule in LEXICAL_RULES:
        for prior in contexts:
            if prior.provider == provider:
                _check_operand_context(prior, context)
            else:
                _check_lexical_replacement(prior, context, deadline, bridge_operation)
    else:
        for prior in contexts:
            _check_operand_context(prior, context)
    return context, entries, inputs



def _check_lexical_replacement(prior, current, deadline, bridge_operation):
    """Keep the scalar replacement's own provider and the output source closure."""
    if prior.provider != SCALAR_AST_PROVIDER or current.provider != FINITE_PROVIDER:
        fail('OperandFamily', 'Only a scalar AST may replace a finite Function coordinate')
    fresh = function_context(current.host, prior.provider, _stage_start(deadline),
                             bridge_operation=bridge_operation)
    _check_operand_context(prior, fresh)
    for name in ('unit_context', 'bridge_registration', 'host_runtime_sha256'):
        if getattr(prior, name) != getattr(current, name):
            fail('SourceChanged', 'The replacement differs in its original Unit or Host authority')
    if any(current.python_sources.get(key) != value for key, value in prior.python_sources.items()):
        fail('PythonSourceChanged', 'The replacement scientific owner differs from the output source closure')
    for path, (version, digest, maximum) in prior.files.items():
        if path not in current.files:
            current._file(Path(path), maximum, digest)
        if current.files[path][:2] != (version, digest):
            fail('SourceChanged', 'A replacement dependency changed after its original read')


def _parameterized_live(module, owner, inputs, rule, options):
    try:
        return module.Live(owner, inputs, rule.live, options)
    except ValueError as error:
        message = str(error)
        if rule in PIECEWISE_TRANSFORMS and rule.live == 'multiply' and message.startswith('Piecewise addition'):
            fail(getattr(error, 'code', 'AlgebraInput'), 'Piecewise multiplication' + message[len('Piecewise addition'):])
        raise


def apply_algebra(host, provider, operation, operands, title, *, started_at):
    rules = _algebra_rules(provider) if type(provider) is str else ()
    if not rules or type(operands) is not dict or type(title) is not str or not 1 <= len(title) <= 256:
        fail('AlgebraInput', 'Choose a supported provider, original Dataset operands and a result title')
    for rule in rules:
        module = _math_module(rule.addition)
        if rule in (*PARAMETERIZED_TRANSFORMS, *LEXICAL_RULES):
            operation_id, names = module.OPERATIONS[rule.live]
        else:
            operation_id, names = module.OPERATION, ('left','right')
        if operation == operation_id:
            break
    else:
        fail('OperationUnavailable', 'The selected Algebra operation is unavailable')
    if set(operands)!=set(names):
        fail('AlgebraInput', 'The selected operation requires its exact declared operands')
    inputs_names = tuple(name for name in names if name in ('left','right','source','replacement'))
    options = {name:operands[name] for name in names if name not in inputs_names}
    context, entries, inputs = _algebra_inputs(host, provider, [operands[name] for name in inputs_names],
                                              module, rule, started_at, 'apply_algebra_operation')
    output = (context._function_owner(inputs[0][0].codec, inputs[0][0].catalog)
              if provider == 'polynomial.scaled_binary64_v1' else context.owner)
    try:
        if rule in LEXICAL_RULES:
            verifier = module.live(output, inputs, rule.live, options)
        elif rule in PARAMETERIZED_TRANSFORMS:
            verifier = _parameterized_live(module, output, inputs, rule, options)
        elif provider == PIECEWISE_ADD_PROVIDER:
            verifier = _math_module('piecewise_product_scale_v1').continued_addition(output, inputs)
        else:
            verifier = getattr(module, rule.live)(output, inputs)
        source = verifier.result(title)
    except ValueError as error:
        fail(getattr(error, 'code', 'AlgebraInput'), str(error))
    raw = output.codec._tcl.call('::GX::workspaceNative','mathematical_carrier_encode',module.encoded(source))
    if type(raw) is not bytes:
        fail('Protocol', 'The native Algebra result lost its carrier identity')
    projections = verifier.projections(source)
    receipt = dict(schema='gxtxt.algebra.result.v1', operation_id=operation,
                   provider_id=provider, classification='exact_identity',
                   precision=rule.precision, operand_datasets=[r[2]['id'] for r in inputs],
                   operand_revision_sha256=[hashlib.sha256(context._text(host.tcl.call(
                       'dict', 'get', entry, 'target', 'revision')).encode('utf-8')).hexdigest() for entry in entries],
                   unit_context_sha256=context.unit_context['fingerprint_sha256'],
                   source_metadata_sha256=projections['source_metadata_sha256'],
                   source_projection_id=projections['source_projection_id'],
                   object_schema_id='urn:gxtxt:p012:proposal:c02-object:v4',
                   source_view_sha256=source['notation']['source_view_sha256'],
                   source_definition_sha256=source['notation']['source_definition_sha256'],
                   carrier_sha256=hashlib.sha256(raw).hexdigest(), carrier_byte_count=len(raw),
                   maximum_wall_ms=90000, maximum_stage_ms=30000, dataset_published=False)
    return AlgebraResult(context, entries, inputs, module, verifier, source, raw, receipt)
