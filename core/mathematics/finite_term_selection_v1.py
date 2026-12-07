"""Bind a bounded ordered term request to an already compiled finite plan."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy

from finite_polynomial_program_v1 import fail


MAX_SELECTED_TERMS = 64


def select_terms(compiled, indices, coordinate_unit, coordinate_count, *, prefix=False):
    """Return distinct physical columns and an ordered mapping for delivery."""
    plan = deepcopy(compiled if prefix else compiled['program'])
    declared_columns = compiled['column_indices']
    if type(coordinate_unit) is not str or coordinate_unit != plan['input_unit']:
        fail('CoordinateUnit', 'Selected terms require the exact stored coordinate Unit')
    if (not 1 <= len(indices) <= MAX_SELECTED_TERMS or
            any(type(index) is not int or abs(index) > 2**53 for index in indices)):
        fail('TermIndices', 'Select one to 64 exact finite indices in delivery order')
    limits = plan['limits'] if prefix else plan
    if (len(indices) > limits['max_terms']
            or coordinate_count * len(indices) > 1048576
            or 32 * coordinate_count * len(indices) > limits['max_retained_bytes']):
        fail('EvaluationBudget', 'Selected terms exceed the declared shape or storage allowance')
    selected = set(indices)
    columns = [index for index in declared_columns if index in selected]
    if len(columns) != len(selected):
        fail('TermIndices', 'A selected index is outside the original declared finite set')
    if prefix:
        plan['column_indices'] = columns
        plan['visit_indices'] = columns.copy()
    positions = {index: position for position,index in enumerate(columns)}
    return plan, columns, [positions[index] for index in indices]
