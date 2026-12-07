"""Canonical scientific scalar checks after bounded native/schema decoding.

This internal gate validates representations without evaluating a model,
rounding values, resolving physical units or granting function admission.
Named constants come only from a held real-typed trusted provider context.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
import math
import re


class ScalarSemanticError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise ScalarSemanticError(code, message)


def _integer_text(value, positive=False):
    if type(value) is not str or not 1 <= len(value) <= 4096:
        _fail("IntegerEncoding", "Scientific integers require bounded exact decimal text")
    pattern = r"[1-9][0-9]*" if positive else r"(?:0|-?[1-9][0-9]*)"
    if re.fullmatch(pattern, value) is None:
        _fail("IntegerEncoding", "Scientific integer text is not canonical")
    # Bounded chunks avoid depending on a process-global Python decimal-int
    # string limit. Do not change that limit for other framework consumers.
    negative = value.startswith("-")
    digits = value[1:] if negative else value
    number = 0
    for start in range(0, len(digits), 256):
        chunk = digits[start:start+256]
        number = number * 10**len(chunk) + int(chunk)
    return -number if negative else number


def _value(value, constants, allow_complex):
    if type(value) is not dict or type(value.get("kind")) is not str:
        _fail("ScalarType", "Scientific scalar requires its explicit typed record")
    kind = value["kind"]
    fields = {
        "integer": {"kind", "decimal"},
        "rational": {"kind", "numerator", "denominator"},
        "binary32": {"kind", "bits"},
        "binary64": {"kind", "bits"},
        "decimal": {"kind", "coefficient", "exponent", "qualification"},
        "named_constant": {"kind", "constant_id"},
        "complex": {"kind", "real", "imaginary"},
    }
    if kind not in fields or set(value) != fields[kind]:
        _fail("ScalarFields", "Scientific scalar has unknown, missing or unrelated fields")
    if kind == "integer":
        _integer_text(value["decimal"])
    elif kind == "rational":
        numerator = _integer_text(value["numerator"])
        denominator = _integer_text(value["denominator"], positive=True)
        if math.gcd(abs(numerator), denominator) != 1:
            _fail("RationalCanonical", "Rational values must already be reduced with canonical zero")
    elif kind in ("binary32", "binary64"):
        width, shift, mask = (8, 23, 255) if kind == "binary32" else (16, 52, 2047)
        bits = value["bits"]
        if type(bits) is not str or re.fullmatch("[0-9a-f]{"+str(width)+"}", bits) is None:
            _fail("BinaryEncoding", "Binary scalar requires its exact lowercase IEEE bit pattern")
        if (int(bits, 16) >> shift) & mask == mask:
            _fail("Nonfinite", "NaN and Infinity are not finite scientific scalar values")
        # No float conversion: precision, sign of zero and subnormals survive.
    elif kind == "decimal":
        _integer_text(value["coefficient"])
        exponent = value["exponent"]
        if type(exponent) is not int or not -100000 <= exponent <= 100000:
            _fail("DecimalExponent", "Decimal exponent is outside the exact bounded contract")
        if type(value["qualification"]) is not str or value["qualification"] not in ("exact", "approximate"):
            _fail("DecimalQualification", "Decimal values require an explicit precision qualification")
        coefficient = value["coefficient"]
        if (coefficient == "0" and exponent != 0) or (coefficient != "0" and coefficient.endswith("0")):
            _fail("DecimalCanonical", "Decimal coefficient/exponent must already be normalized")
    elif kind == "named_constant":
        identity = value["constant_id"]
        if type(identity) is not str or re.fullmatch(r"[A-Za-z][A-Za-z0-9_.:-]{0,127}", identity) is None:
            _fail("ConstantIdentity", "Named constant requires its exact bounded identity")
        if identity not in constants:
            _fail("ConstantUnavailable", "Named constant is absent from the held admitted real provider context")
    else:
        if not allow_complex:
            _fail("ComplexComponent", "Complex components must use real scalar representations")
        _value(value["real"], constants, False)
        _value(value["imaginary"], constants, False)
    return kind


def check_scalar(value, *, admitted_real_named_constants=frozenset()):
    """Check one already bounded decoded scalar, preserving its source value.

    This does not load or maintain another constant registry. The caller holds
    the real installed provider/schema/source context and supplies its immutable
    admitted REAL constant identities, after the original pinned provider/type
    owner has established that meaning. IDs alone cannot prove realness. This
    helper checks membership only; payload fields cannot extend that context.
    Retained Numeric state has a separate exact dtype/profile contract; its
    specifically authorized nonfinite constraint slots are not scalar literals.
    """
    if type(admitted_real_named_constants) is not frozenset or len(admitted_real_named_constants) > 4096:
        _fail("ConstantContext", "Named constant context must be a bounded trusted immutable snapshot")
    if any(type(identity) is not str or re.fullmatch(r"[A-Za-z][A-Za-z0-9_.:-]{0,127}", identity) is None for identity in admitted_real_named_constants):
        _fail("ConstantContext", "Trusted constant context contains an invalid identity")
    kind = _value(value, admitted_real_named_constants, True)
    return {"schema": "gxtxt.math.scalar-encoding-check.v1", "kind": kind,
            "scalar_encoding_valid": True, "source_value_preserved": True,
            "mathematical_admission": False}
