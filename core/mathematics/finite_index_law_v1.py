"""Exact finite-index relationships, not accumulation or model evaluation.

The common owner must first validate the complete installed finite-index schema
and admit this explicit oriented-start/terminal rule profile. A matching data
shape cannot choose a rule convention or establish provider/Unit authority.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from scalar_semantics_v1 import check_scalar, _integer_text


class FiniteIndexError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def _fail(code, message):
    raise FiniteIndexError(code, message)


def _integer(value):
    check_scalar(value)
    if value["kind"] != "integer":
        _fail("IndexInteger", "Index endpoints, step and selections require exact integers")
    return _integer_text(value["decimal"])


def _zero(value):
    check_scalar(value)
    kind = value["kind"]
    if kind == "integer":
        return value["decimal"] == "0"
    if kind == "rational":
        return value["numerator"] == "0"  # Original scalar owner proved reduction.
    if kind == "decimal":
        return value["coefficient"] == "0"
    if kind in ("binary32", "binary64"):
        width = 32 if kind == "binary32" else 64
        return int(value["bits"], 16) & ((1 << (width - 1)) - 1) == 0
    _fail("EmptyIdentityUnavailable", "No admitted real zero identity was established")


def check_finite_index_law(policy):
    """Check counts/membership without enumerating or converting source values.

    lower is the start anchor, upper the oriented terminal. Explicit permutation
    selects actual finite visit order; direction still describes the signed base
    progression. This version does not certify a floating reduction, coefficient
    values, binder/source association, physical identity Unit or convergence.
    """
    bounds = policy["range"]
    lower = _integer(bounds["lower"])
    upper = _integer(bounds["upper"])
    step = _integer(bounds["step"])
    if step == 0:
        _fail("IndexStep", "Finite progression requires a nonzero exact step")
    traversal = policy["traversal"]
    if traversal["direction"] != ("ascending" if step > 0 else "descending"):
        _fail("IndexDirection", "Traversal direction must match the signed base progression")
    sign = 1 if step > 0 else -1
    first_offset = 0 if bounds["lower_inclusive"] else 1
    distance = sign * (upper - lower)
    # Python // is mathematical floor, including negative endpoints/distances.
    last_offset = (distance if bounds["upper_inclusive"] else distance - 1) // abs(step)
    count = max(0, last_offset - first_offset + 1)
    declared = policy["term_count"]
    if type(declared) is not int or declared != count:
        _fail("IndexTermCount", "Declared term count differs from the exact progression")
    if count > policy["work_budget"]["max_terms"]:
        _fail("IndexTermBudget", "Exact term count exceeds the declared finite work budget")
    empty_policy = policy["empty_range_policy"]
    if empty_policy == "unit_typed_additive_identity":
        if "empty_identity" not in policy or not _zero(policy["empty_identity"]["value"]):
            _fail("EmptyIdentity", "An explicit mathematical additive identity must be zero")
    elif empty_policy != "reject":
        _fail("EmptyPolicy", "Unknown finite empty-range policy")
    elif "empty_identity" in policy:
        _fail("EmptyPolicy", "Reject-empty policy cannot carry another identity rule")
    if count == 0 and empty_policy == "reject":
        _fail("EmptyRange", "The exact progression is empty and its policy rejects empty sets")
    order = traversal["order_policy"]
    if order == "index_order":
        if "permutation" in traversal:
            _fail("IndexPermutation", "Index-order traversal cannot carry an unused permutation")
    elif order == "explicit_permutation":
        selection = traversal.get("permutation")
        if type(selection) is not list or len(selection) > 4096 or len(selection) != count:
            _fail("IndexPermutation", "Permutation must contain the exact finite term set")
        selected = set()
        for encoded in selection:
            index = _integer(encoded)
            offset, residue = divmod(index - lower, step)
            if residue != 0 or offset < first_offset or offset > last_offset or index in selected:
                _fail("IndexPermutation", "Permutation has a duplicate, missing or off-grid index")
            selected.add(index)
    else:
        _fail("IndexOrder", "Unknown finite traversal order")
    bindings = policy["coefficient_bindings"]
    if len(bindings) != len({row["symbol_id"] for row in bindings}):
        _fail("CoefficientDuplicate", "Coefficient bindings require unique exact Symbol identities")
    if count:
        first = lower + first_offset * step
        last = lower + last_offset * step
        smallest, largest = min(first, last), max(first, last)
        for binding in bindings:
            origin = _integer(binding["index_origin"])
            length = binding["length"]
            if (binding["association"] != "dense_consecutive" or type(length) is not int or
                    not 0 <= length <= 65536 or smallest < origin or largest >= origin + length):
                _fail("CoefficientIndexCoverage", "Finite indices exceed the declared dense coefficient axis")
    return {"schema": "gxtxt.math.finite-index-law-receipt.v1",
            "range_convention": "oriented_start_terminal.v1", "term_count": count,
            "first_anchor_offset": first_offset if count else None,
            "last_anchor_offset": last_offset if count else None,
            "actual_visit_order": order, "coefficient_axes_checked": len(bindings),
            "finite_index_relationships_valid": True,
            "binder_source_association_checked": False, "coefficient_values_checked": False,
            "empty_identity_Unit_checked": False, "accumulation_authority_checked": False,
            "convergence_checked": False, "provider_admission": False,
            "mathematical_admission": False}
