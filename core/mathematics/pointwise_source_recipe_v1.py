"""Compose a pointwise-sum recipe from two authenticated physical Function sources."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy

from pointwise_quantity_domains_v1 import _scalar_signature
from pointwise_source_addition_v1 import _operand, _project

OPERATION = 'gxtxt.quantity.pointwise-add.v1'


def referenced_sum_recipe(codec, catalog, operators, operands, title):
    """Preserve both source revisions, shared coordinate and qualified intersection."""
    if type(title) is not str or not 1 <= len(title) <= 256:
        raise ValueError('Enter a title between 1 and 256 characters.')
    if len(operands) != 2:
        raise ValueError('A pointwise sum requires two ordered operands.')
    rows = [_operand(codec, wire, receipt) for wire, receipt in operands]
    sources = [source for source, _ in rows]
    refs = [ref for _, ref in rows]
    graph = _project(catalog, operators, rows, [receipt for _, receipt in operands])
    origin = dict(kind='derived', method_id=OPERATION, sources=refs,
                  statement='Pointwise addition of the two cited scalar Functions.')
    coordinate, response = [_scalar_signature(sources[0])[role][1] for role in ('free_input', 'output')]
    symbols = []
    for ident, label, role, unit in [('u', 'u', 'free_input', coordinate), ('response', 'h', 'output', response)]:
        symbols.append(dict(id=ident, label=label, role=role, origin=deepcopy(origin),
                            type=dict(kind='scalar', number_kind='real', shape=[], unit=deepcopy(unit),
                                      precision_intent='binary64')))
    domains = {}
    for slot, coverage in [('definition', 'mathematical_definition'), ('admitted_evaluation', 'declared_admission')]:
        domains[slot] = dict(status='available', domain_id='domain.' + slot, frame_id='common_scalar_coordinate',
                             coordinates=[dict(role='independent', symbol_id='u', unit=deepcopy(coordinate))],
                             coordinate_order=['u'], orientation='direct', representation=graph['domains'][slot],
                             coverage=dict(kind=coverage, sources=deepcopy(refs),
                                           qualified_statement='Intersection of the corresponding source domains.'),
                             origin=deepcopy(origin))
    for slot, status, reason in [('training', 'not_applicable', 'Training information belongs to each fitted operand.'),
                                 ('held_validation', 'not_applicable', 'The pointwise addition has no separate held validation.'),
                                 ('requested_query_or_sample', 'not_requested', 'Constructing the sum requests no samples.')]:
        domains[slot] = dict(status=status, reason=reason, origin=deepcopy(origin))
    precisions = [source['scientific_status']['source_precision'] for source in sources]
    types = {precision['source_exactness'] for precision in precisions}
    exactness = (types.pop() if len(types) == 1 else ('unknown' if 'unknown' in types else 'mixed'))
    representations = sorted({rep for precision in precisions for rep in precision['representations']})
    budgets = [source['evaluation_policy']['budgets'] for source in sources]
    limits = {field:min(b[field] for b in budgets) for field in
              ('max_terms', 'max_samples', 'max_primitive_work', 'max_retained_bytes', 'timeout_ms')}
    limits['cancellation_required'] = True
    permits_sampling = all(
        receipt.get('sample_evaluation_available') is True
        and 'evaluate' in source['evaluation_policy']['operations']
        and source['evaluation_policy']['precision_intent'] == 'binary64'
        for source, (_, receipt) in zip(sources, operands, strict=True))
    if permits_sampling:
        # Independent stages admit the sum, sample two sources, and verify the addition.
        limits['timeout_ms'] = 60000 + sum(min(30000, item['timeout_ms']) for item in budgets)
    citations = [dict(label=ref['id'], identifier='urn:uuid:' + source['identity']['instance_id'] +
                      '#revision=' + str(source['identity']['scientific_revision'])) for source, ref in rows]
    return dict(schema='gxtxt.mathematical.ast-recipe.v1', definition=graph['definition'], symbols=symbols,
                constants=[], parameters=[], domains=domains, scientific_assumptions=[], convergence=dict(claims=[]),
                source_precision=dict(source_exactness=exactness, representations=representations,
                                      rounding_policy='not_applicable', origin=deepcopy(origin)),
                evaluation_policy=dict(default_action='notation_only', operations=['evaluate'] if permits_sampling else [], precision_intent='binary64',
                                       budgets=limits, assumptions=[], finite_policies=[]),
                metadata=dict(title=title, description='Pointwise sum over the common source domain.',
                              tags=['algebra', 'pointwise-addition'], references=citations, origin=deepcopy(origin)))
