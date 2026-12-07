"""Evaluate selected pilot branches through the original retained Numeric guard."""
# SPDX-License-Identifier: GPL-3.0-or-later
import math

from gxtxt_finite_function_evaluation_v1 import NumericActor, encoded, fail, typed, vector
from gxtxt_mathematical_worker_v1 import identity


PROVIDER = 'function.piecewise_real_v1'
OPERATORS = {'add': '+', 'subtract': '-', 'multiply': '*', 'divide': '/', 'power': '^', 'negate': '-'}
MAX_POINTS = 4096
MAX_TOKENS = 1024
MAX_SYMBOLS = 63  # One slot is reserved for the coordinate.
RECEIPT_FIELDS = ('schema', 'backend_sha256', 'before_sha256', 'after_sha256', 'child_pid',
                  'executed_source_count', 'loaded_library_count')


def _binary64(value):
    return type(value) is float and math.isfinite(value)


def _compile_branch(branch):
    if type(branch) is not dict or branch.keys() != {'program', 'coordinates', 'scalars'}:
        fail('ExecutionContract', 'Invalid admitted piecewise branch operands')
    program, coordinates, scalars = (branch[key] for key in ('program', 'coordinates', 'scalars'))
    if (type(coordinates) is not list or not 1 <= len(coordinates) <= MAX_POINTS
            or not all(map(_binary64, coordinates)) or type(scalars) is not list
            or len(scalars) > MAX_SYMBOLS or not all(map(_binary64, scalars))
            or type(program) is not list or not 1 <= len(program) <= MAX_TOKENS):
        fail('ExecutionContract', 'The selected branch requires a bounded binary64 program and operands')
    expressions, tokens = [], []
    consumed, bound = set(), set()
    coordinate_used = False
    for row in program:
        if type(row) is not list or not row or type(row[0]) is not str:
            fail('ExecutionContract', 'Invalid piecewise expression instruction')
        tag, *operands = row
        if tag == 'coordinate' and not operands:
            expression, count = 'x', 1
            coordinate_used = True
        elif (tag == 'scalar' and len(operands) == 1 and type(operands[0]) is int
              and 0 <= operands[0] < len(scalars)):
            slot = operands[0]
            bound.add(slot)
            expression, count = f's{slot}', 1
        elif (tag in OPERATORS and len(operands) == (1 if tag == 'negate' else 2)
              and all(type(index) is int and 0 <= index < len(expressions) for index in operands)):
            count = 3 + sum(tokens[index] for index in operands)
            if count > MAX_TOKENS:
                fail('EvaluationBudget', 'The expanded selected expression exceeds the Numeric token allowance')
            consumed.update(operands)
            left = expressions[operands[0]]
            expression = f'(-{left})' if tag == 'negate' else f'({left}{OPERATORS[tag]}{expressions[operands[1]]})'
        else:
            fail('ExecutionContract', 'The selected expression contains an unsupported instruction')
        expressions.append(expression)
        tokens.append(count)
    if len(consumed) != len(program) - 1 or len(bound) != len(scalars):
        fail('ExecutionContract', 'The selected expression contains an unused instruction or scalar slot')
    symbols = {'x': coordinates, **{f's{index}': value for index, value in enumerate(scalars)}}
    return expressions[-1], symbols, coordinate_used, len(coordinates) * tokens[-1]


class PiecewiseActor(NumericActor):
    selector = 'expression_evaluate'
    capability = 'safe_mathematical_expressions'
    provider = PROVIDER
    arguments = ('expression', 'symbols', 'symbol_units')

    def __init__(self, context, budget, saved_actor):
        if context.provider != self.provider or context.bridge_operation != 'evaluate_dataset_function':
            fail('ExecutionContract', 'Piecewise Numeric evaluation requires a canonical Dataset read')
        maximum = budget['max_wall_time_ms']
        if type(maximum) is not int or not 1 <= maximum <= 30000:
            fail('EvaluationBudget', 'The piecewise deadline is outside its admitted range')
        context.deadline = min(context.deadline, context.started_at + maximum / 1000.)
        operation, = [row for row in context.declaration.declaration()['operations']
                      if row['operation_id'] == 'evaluate']
        authority = operation['authority']
        if (authority['owner_kind'] != 'module' or authority['owner_id'] != 'math.numeric'
                or authority['api_id'] != 'NUMERIC_API_v1' or authority['api_version'] != 1
                or authority['operation_id'] != self.selector):
            fail('ExecutionContract', 'The piecewise declaration must name the original Numeric expression owner')
        super().__init__(context, budget, saved_actor)

    def _capture_source(self, path, row):
        held = self.context.files.get(str(path))
        if held is None:
            return super()._capture_source(path, row)
        self.context.remaining_ms()
        status = path.stat(follow_symlinks=False)
        if (status.st_size != row['size'] or identity(status) != held[0] or row['sha256'] != held[1]):
            fail('SourceChanged', 'A held piecewise dependency differs from the installed Numeric actor')

    def run_branches(self, branches):
        """Execute only admitted nonempty branches, in supplied plan order."""
        if type(branches) is not list or not 1 <= len(branches) <= MAX_POINTS:
            fail('EvaluationBudget', 'Piecewise sampling requires nonempty selected branches')
        prepared = []
        coordinate_count = work = 0
        limit = self.budget['max_output_bytes']
        for branch in branches:
            expression, symbols, coordinate_used, branch_work = _compile_branch(branch)
            coordinate_count += len(symbols['x'])
            work += branch_work
            if (coordinate_count > MAX_POINTS or work > self.budget['max_work_units']
                    or 8 * coordinate_count > limit):
                fail('EvaluationBudget', 'The combined piecewise request exceeds its admitted numerical allowance')
            prepared.append((expression, symbols, coordinate_used))

        results = []
        size = 0
        for expression, symbols, coordinate_used in prepared:
            units = dict.fromkeys(symbols, '1')
            self.context.remaining_ms()
            result, child = self.run([typed(item) for item in (expression, symbols, units)],
                                     options=typed({'output_unit': '1'}))
            if (result.get('schema') != 'gxtxt.numeric_expression.v1' or result.get('unit') != '1'
                    or result.get('expression') != expression):
                fail('EvaluationCorrespondence', 'The returned expression or Unit differs from the admitted branch')
            count = len(symbols['x'])
            values = list(vector(result, 'values', count if coordinate_used else 1))
            if not coordinate_used:
                values *= count
            receipt = {field: str(child[field]) for field in RECEIPT_FIELDS}
            receipt['actual_child_runtime_checked'] = True
            size += len(encoded(receipt)) + 8 * len(values)
            if size > limit:
                fail('EvaluationBudget', 'The combined piecewise result exceeds its admitted output allowance')
            results.append((values, receipt))
        self.context.assert_current(full_digest=True)
        return results
