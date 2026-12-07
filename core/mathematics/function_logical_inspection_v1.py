"""Typed data projection of the same complete Function admitted by its reader.

The caller retains canonical Dataset, source, Unit, provider and Resource
authority. This module neither reads a pathname nor grants scientific admission,
evaluation, fitting, convergence, publication or editor capabilities.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import json

from ordered_scalar_v1 import OrderedRealContext, OrderedScalarError

SCHEMA = 'gxtxt.function.logical_inspection.v1'
MAX_BYTES = 64 * 1024 * 1024
BINDING_FIELDS = (
    'dataset_id', 'dataset_revision', 'carrier_sha256', 'carrier_byte_count',
    'provider_id', 'profile_sha256', 'unit_context_sha256', 'object_schema_id',
    'source_projection_id', 'source_definition_sha256',
    'source_metadata_sha256', 'source_view_sha256',
)


class LogicalInspectionError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def project(source, receipt, owner, context):
    """Project only an original reader's already admitted source and fixed owner.

    Scalar records, list order, branch/binder policies and every original C02/C03
    field remain intact. Human-friendly exact real views are optional; their
    budget or unsupported kinds never narrow or round the authoritative value.
    """
    source_schema = 'gxtxt.mathematical.function.proposal.v4'
    if receipt['provider_id'] == 'function.laplace_rectangular_pulse_v1':
        source_schema = 'gxtxt.mathematical.function.laplace-pulse.v1'
        if (receipt['object_schema_id'] != 'urn:gxtxt:mathematics:laplace-pulse-function:v1'
                or receipt['source_projection_id'] != 'urn:gxtxt:mathematics:source-projection:complete:v1'
                or receipt.get('formal_only') is not True):
            raise ValueError('Logical inspection requires the original formal pulse schema and projection')
    if (source.get('schema') != source_schema
            or receipt.get('mathematical_dataset_admission') is not True
            or receipt.get('registered_execution_performed') is not False
            or source['provider'] != owner.binding
            or receipt['provider_id'] != context.provider
            or source['provider']['provider_id'] != context.provider
            or receipt['unit_context_sha256'] != context.unit_context['fingerprint_sha256']):
        raise ValueError('Logical inspection requires the same original admitted Function read')

    binding = {field: deepcopy(receipt[field]) for field in BINDING_FIELDS}
    if hasattr(context, 'read_contract'):
        reference = context.read_contract['reference']
        if (receipt.get('read_contract') != reference or reference['provider_id'] != context.provider
                or reference['manifest_sha256'] != source['provider']['manifest_sha256']
                or receipt.get('historical_definition_contract_checked') is not True
                or receipt.get('current_runtime_separately_checked') is not True):
            raise ValueError('Historical inspection requires separately checked definition and current runtime owners')
        units = context.read_unit_authority
        declaration = context.read_current_declaration
        binding.update(read_contract=deepcopy(reference),
            historical_definition_contract_checked=True, current_runtime_separately_checked=True)
    else:
        if any(key in receipt for key in ('read_contract', 'historical_definition_contract_checked',
                                          'current_runtime_separately_checked')):
            raise ValueError('Current inspection cannot carry a historical read contract')
        units = context.unit_authority
        # The current retained polynomial keeps its C01 manifest on the source owner.
        declaration = owner.declaration if context.provider == 'polynomial.scaled_binary64_v1' else context.declaration

    if owner.authority is not units:
        raise ValueError('Logical inspection requires the Unit owner selected by the admitted read')
    units.check_source_context(source['unit_context'])
    source_unit = source['unit_context']['fingerprint_sha256']
    if units is context.unit_authority:
        if source_unit != receipt['unit_context_sha256'] or 'source_unit_context_sha256' in receipt:
            raise ValueError('The stored Function and its current Unit read receipt disagree')
    elif source_unit == receipt['unit_context_sha256'] or receipt.get('source_unit_context_sha256') != source_unit:
        raise ValueError('The stored Function and its historical Unit read receipt disagree')
    else:
        binding['source_unit_context_sha256'] = source_unit
    installed = declaration.declaration()
    if installed['provider_id'] != context.provider:
        raise ValueError('The installed operation declaration belongs to another Function provider')

    symbols = {symbol['id']: symbol for symbol in source['symbols']}
    order = OrderedRealContext()
    resolved = []
    state = None

    def exact_real(value):
        # A readable view must not construct enormous decimal powers or change
        # Python's process-global integer limits. The typed scalar stays exact.
        if value.get('kind') == 'decimal' and abs(value['exponent']) > 4096:
            return dict(status='unavailable', reason='Exact readable value exceeds its bounded decimal profile')
        try:
            fraction = order.value(value)
            if max(abs(fraction.numerator).bit_length(), fraction.denominator.bit_length()) > 8192:
                return dict(status='unavailable', reason='Exact readable value exceeds its bounded digit profile')
            numerator, denominator = str(fraction.numerator), str(fraction.denominator)
        except (OrderedScalarError, ValueError) as error:
            return dict(status='unavailable', reason=str(error))
        negative_zero = (value.get('kind') in ('binary32', 'binary64')
                         and value.get('bits') in ('80000000', '8000000000000000'))
        text = '-0' if negative_zero else numerator if denominator == '1' else numerator+'/'+denominator
        return dict(status='available', numerator=numerator, denominator=denominator,
                    negative_zero=negative_zero, text=text)

    for parameter in source['parameters']:
        symbol_id = parameter['symbol_id']
        symbol = symbols[symbol_id]
        current = parameter['value']
        if (current['kind'] == 'indexed_dense' and current['logical_order'] == 'row_major'
                and current['storage']['kind'] == 'inline_exact_values'):
            for component, value in zip(current['components_row_major'], current['storage']['values_row_major'], strict=True):
                resolved.append(dict(owner_kind='parameter', symbol_id=symbol_id,
                    declaration_role=parameter['declaration_role'], component=deepcopy(component),
                    source_target=dict(kind='parameter_component',symbol_id=symbol_id,component_id=component['component_id']),
                    type=deepcopy(symbol['type']), typed_value=deepcopy(value), exact_real_view=exact_real(value)))
            continue
        if current['kind'] == 'scalar':
            scalar = deepcopy(current['value'])
            target = dict(kind='parameter_component', symbol_id=symbol_id,
                          component_id=current['component']['component_id'])
        elif current['kind'] == 'scalar_retained':
            # Only the original admitted retained owner resolves its embedded
            # state. No new model interpretation or source-selected loader.
            if (source['definition']['kind'] != 'retained_numeric_model'
                    or receipt['provider_id'] != 'polynomial.scaled_binary64_v1'):
                raise ValueError('This admitted retained profile has no current-value resolver')
            if state is None:
                state, _, _ = owner.checked_state(source['definition']['retained_model'])
            reference = current['reference']
            contained = reference['source']
            target = dict(kind='retained_state',
                          state_projection_sha256=contained['state_projection_sha256'],
                          value_path=deepcopy(contained['value_path']),
                          selection=dict(kind='numeric_element', block_id=contained['block_id'],
                                         logical_flat_index=reference['logical_flat_index']))
            scalar = state.select(target).finite_scalar()
        else:
            raise ValueError('The admitted Parameter has no supported logical value projection')
        resolved.append(dict(owner_kind='parameter', symbol_id=symbol_id,
            declaration_role=parameter['declaration_role'],
            component=deepcopy(current['component']), source_target=target,
            type=deepcopy(symbol['type']), typed_value=scalar,
            exact_real_view=exact_real(scalar)))

    for constant in source['constants']:
        symbol_id = constant['symbol_id']
        symbol = symbols[symbol_id]
        assignment = symbol['declared_assignment']
        if assignment['kind'] == 'scalar':
            typed = deepcopy(assignment['value'])
            real = exact_real(typed)
        elif assignment['kind'] == 'boolean' and type(assignment['value']) is bool:
            typed = dict(kind='boolean', value=assignment['value'])
            real = dict(status='not_applicable', reason='A Boolean Constant is not a numeric scalar')
        else:
            raise ValueError('The admitted Constant has no supported logical value projection')
        resolved.append(dict(owner_kind='constant', symbol_id=symbol_id,
            source_target=dict(kind='constant', symbol_id=symbol_id),
            type=deepcopy(symbol['type']), typed_value=typed, exact_real_view=real))

    result = dict(schema=SCHEMA,
        source_binding=binding,
        authority=dict(basis='original_admitted_dataset_read',
            mathematical_dataset_admission=True, registered_execution_performed=False,
            projection_grants_authority=False, evaluation_performed=False),
        logical_source=deepcopy(source), resolved_values=resolved,
        capability_status=dict(projection_only=True, numerical_evaluation_performed=False,
            fit_performed=False, convergence_proven_by_projection=False,
            separate_registered_operations=dict(status='installed_declaration_only',
                operations=deepcopy(installed['operations']),
                reason='Installed declarations are not execution permission; each public operation must perform its original admission.')))
    raw = json.dumps(result, ensure_ascii=False, separators=(',', ':'), allow_nan=False).encode('utf-8')
    if not 1 <= len(raw) <= MAX_BYTES:
        raise LogicalInspectionError('InspectionLimit', 'Complete logical Function inspection exceeds its 64 MiB output profile')
    return raw
