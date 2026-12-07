"""Raise a dimensionless scalar Function to an exact, stored integer exponent."""
# SPDX-License-Identifier: GPL-3.0-or-later
from pathlib import Path

from ast_function_v1 import fail
from ast_scalar_quotient_v1 import ScalarQuotient, StoredScalarQuotient, checked_references, encoded


OPERATION = 'gxtxt.ast.integer-power.v1'
# Exact integer range of the Cartesian domain owner's bounded power rule.
EXPONENTS = frozenset(str(n) for n in range(-16, 17))


def operand_references(source):
    return checked_references(source, OPERATION)


class IntegerExponent:
    operation = OPERATION
    operator = 'gxtxt.math.arithmetic.power.v1'
    schema = 'urn:gxtxt:p012:proposal:operator:arithmetic-power:v1'
    name = 'power'
    implementation = Path(__file__)

    def _check_operands(self, definition, root):
        super()._check_operands(definition, root)
        exponent = next((node for node in definition['nodes'] if node['id'] == root['children'][1]), None)
        if exponent and exponent['operator_id'] == 'gxtxt.math.literal.scalar.v1' and not exponent['children']:
            value = exponent['attributes'].get('value', {})
            if value.get('kind') == 'integer' and value.get('decimal') in EXPONENTS:
                return
        fail('OperandExponent', 'Choose a right Function containing one exact integer literal from −16 through 16')


class ScalarIntegerPower(IntegerExponent, ScalarQuotient):
    """Construct using both original Dataset bindings and the public domain checks."""


class StoredScalarIntegerPower(IntegerExponent, StoredScalarQuotient):
    """Revalidate the original exponent and domain in a published Function."""
