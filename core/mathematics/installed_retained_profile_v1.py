"""Admit a retained value against a trusted installed scientific profile.

The original host owns profile/source/backend/Unit permissions and lifetime.
This fixed worker rule never loads a payload-selected implementation or NumPy.
Successful state admission is distinct from evaluation and C02/C03 publication.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import hashlib
import json

from retained_state_transport_v1 import RetainedState
from scaled_polynomial_semantics_v1 import RULE, check_scaled_polynomial

SCHEMA = 'urn:gxtxt:p012:proposal:complete-retained-state:v1'
TARGET = 'urn:gxtxt:p012:proposal:retained-target:v1'


class InstalledProfileError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(code, message):
    raise InstalledProfileError(code, message)


def check_installed_retained_model(codec, catalog, schema_rows, declaration,
                                   prepared, profile_bytes):
    """Use only a code-pinned profile selected by original installed discovery."""
    if type(profile_bytes) is not bytes or not 1 <= len(profile_bytes) <= 65536:
        fail('ProfileUnavailable', 'Installed retained profile exceeds its bounded contract')
    profile = codec.decode(profile_bytes)
    keys = {'schema', 'profile_id', 'version', 'provider_id', 'semantic_rule_id',
            'rule_source_sha256', 'owner', 'dependencies', 'delegate', 'unit_id',
            'allowed_construction_statuses', 'maximum_query_values', 'backend_manifest'}
    if (set(profile) != keys or profile['schema'] != 'gxtxt.installed.retained-profile.v1' or
            profile['semantic_rule_id'] != RULE or profile['unit_id'] != '1' or
            profile['maximum_query_values'] != 4096 or
            profile['allowed_construction_statuses'] != ['synthetic_declared_unaccepted', 'retained_theory']):
        fail('ProfileUnavailable', 'This installed retained profile has no admitted fixed semantic rule')
    declared = declaration.declaration()
    if (declared['provider_id'] != profile['provider_id'] or
            declared['provider_version'] != profile['version'] or
            declared['implementation_sha256'] != profile['rule_source_sha256']):
        fail('ProfileIdentity', 'Installed declaration and scientific profile differ')
    operations = declared['operations']
    if len(operations) != 1:
        fail('ProfileOperation', 'This profile requires its one original registered evaluation operation')
    operation = operations[0]
    delegate = profile['delegate']
    authority = operation['authority']
    if (operation['operation_id'] != 'evaluate' or operation['operation_version'] != 1 or
            operation['semantic_validator_ids'] != [RULE] or
            operation['unit_domain_binding_policy_id'] != 'gxtxt.unit-policy.scaled-polynomial.dimensionless.v1' or
            delegate != {'api_id': 'NUMERIC_API_v1', 'api_version': 1,
                         'provider_id': 'math.numeric', 'operation_id': 'polynomial_evaluate',
                         'capability': 'polynomial_fit', 'entry_source_sha256': authority['implementation_sha256']} or
            authority['api_id'] != delegate['api_id'] or authority['api_version'] != 1 or
            authority['owner_id'] != 'math.numeric' or authority['operation_id'] != 'polynomial_evaluate' or
            authority['admission'] != 'installed_registered_public_owner'):
        fail('ProfileOperation', 'Installed profile does not bind the actual original Numeric delegate')
    supplied = prepared.named()
    if set(supplied) != {'state'} or prepared.receipt()['operation_id'] != 'evaluate':
        fail('ProfileArguments', 'The installed polynomial operation requires exactly one complete state argument')
    value = supplied['state']
    profile_sha = hashlib.sha256(profile_bytes).hexdigest()
    if (value['state_profile'] != {'id': profile['profile_id'], 'version': profile['version'],
                                  'profile_sha256': profile_sha} or
            value['owner'] != profile['owner'] or value['dependencies'] != profile['dependencies']):
        fail('ModelSourceIdentity', 'Retained state must bind this actual installed profile and original backend sources')
    if value['construction_status'] not in profile['allowed_construction_statuses']:
        fail('ModelInferenceUnavailable', 'The declared model profile does not admit accepted fit or covariance claims')
    rows = {row['schema_id']: row for row in schema_rows}
    state_bytes = json.dumps(value, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    state = RetainedState(codec, catalog, state_bytes, rows[SCHEMA]['sha256'], rows[TARGET]['sha256'])
    proof = check_scaled_polynomial(state)
    result = {'schema': 'gxtxt.installed.retained-state-receipt.v1',
              'provider_id': profile['provider_id'], 'provider_version': profile['version'],
              'profile_id': profile['profile_id'], 'profile_sha256': profile_sha,
              'semantic_rule_id': RULE, 'rule_source_sha256': profile['rule_source_sha256'],
              'state_projection_sha256': state.projection_sha256,
              'state_canonical_sha256': hashlib.sha256(codec.canonical(state_bytes).encode('utf-8')).hexdigest(),
              'degree': proof.degree, 'derived_operations': proof.derived_operations,
              'original_typed_state_checked': True, 'profile_state_semantics_admitted': True,
              'source_backend_and_unit_authority_checked': False,
              'registered_execution_performed': False, 'mathematical_dataset_admission': False}
    return state, result
