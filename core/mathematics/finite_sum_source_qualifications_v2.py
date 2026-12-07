"""Verify declarations and precision for a finite polynomial source against its original owners."""
# SPDX-License-Identifier: GPL-3.0-or-later
from ast_function_v1 import FIELDS, fail
from scalar_semantics_v1 import check_scalar


def _source_values(value, representations, path):
    """Distinguish provenance from the integer origin of a declared vector axis."""
    if isinstance(value,list):
        approximate = False
        for index, child in enumerate(value):
            approximate |= _source_values(child,representations,path+(index,))
        return approximate
    if not isinstance(value,dict):
        return False
    axis = (len(path) == 5 and path[0] == 'parameters' and type(path[1]) is int
            and path[2:4] == ('value','axes') and type(path[4]) is int)
    if 'origin' in value and not axis:
        origin = value['origin']
        if origin['kind'] != 'declared' or origin['sources']:
            fail('DeclarationOrigin', 'Finite-sum construction requires the original declared source')
    kind = value.get('kind')
    if kind in {'integer','rational','decimal','binary32','binary64','named_constant','complex'}:
        check_scalar(value)
        representations.add(kind)
        return kind in {'binary32','binary64'} or (kind == 'decimal' and value['qualification'] != 'exact')
    approximate = False
    for name,child in value.items():
        approximate |= _source_values(child,representations,path+(name,))
    return approximate


def check_finite_declarations(owner, source):
    for binder in source['definition']['binders']:
        if binder['rule'] != owner.binder_rule:
            fail('BinderRule', 'The sum must retain the lexical rule of its exact installed provider')
    domains = source['domains']
    for slot in ('training', 'held_validation'):
        if domains[slot]['status'] != 'not_applicable':
            fail('ObservationEvidence', 'Declared finite sums cannot supply observational evidence')
    domain_ids = {domain['domain_id'] for domain in domains.values() if domain['status'] == 'available'}
    for slot, purpose in (('definition','mathematical_definition'), ('admitted_evaluation','declared_admission'),
                          ('requested_query_or_sample','requested_queries')):
        domain = domains[slot]
        if domain['status'] == 'available' and (domain['coverage']['kind'] != purpose or domain['coverage']['sources']):
            fail('DomainCoverage', 'The domain must retain its original purpose and declared coverage')
    assumptions = source['scientific_assumptions']
    ids = {row['id'] for row in assumptions}
    if len(assumptions) != len(ids) or not set(source['evaluation_policy']['assumptions']) <= ids:
        fail('AssumptionIdentity', 'Each assumption must have its own exact declared identity')
    if any('domain_id' in row and row['domain_id'] not in domain_ids for row in assumptions):
        fail('AssumptionDomain', 'A scientific assumption must name an actual source domain')
    for row in source['convergence']['claims']:
        claim = row['claim']
        if (claim['classification'] != 'unknown' or claim['spatial_mode'] != 'not_assessed' or
                claim['term_mode'] != 'not_assessed' or claim['evidence'] or
                claim['error_assessment']['kind'] != 'unavailable'):
            fail('ConvergenceEvidence', 'Finite-sum construction cannot establish a convergence or error bound')
        if claim['domain']['status'] == 'available' and claim['domain'] not in domains.values():
            fail('ConvergenceDomain', 'The qualification must retain its exact declared domain')
    representations = set()
    precision = source['scientific_status']['source_precision']
    approximate = _source_values(precision, representations, ('source_precision',))
    for key in FIELDS:
        approximate |= _source_values(source[key], representations, (key,))
    if (precision['source_exactness'] not in {'exact','approximate','mixed'} or
            not representations <= set(precision['representations']) or
            (approximate and precision['source_exactness'] == 'exact')):
        fail('SourcePrecision', 'The source precision must cover each original scalar representation')
    if source['scientific_status'] != owner._status(owner.recipe(source)):
        fail('ScientificStatus', 'A declared finite sum must preserve its original unevaluated scientific status')
    if source['inference'] != owner.absent('Declared function; no fitted inference, accepted fit or covariance.'):
        fail('InferenceEvidence', 'The constructor cannot manufacture inference evidence')
    if source['presentation'] != dict(default_view='notation', intents=[]):
        fail('Presentation', 'The declaration supplies its source notation without execution or Graph intents')
