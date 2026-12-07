"""Choose binary64 graph coordinates within proven connected piecewise intervals."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction
import math

def _bound(edge):
    if edge['kind'] != 'finite':
        return None
    value = edge['value']
    if value['kind'] == 'integer':
        return Fraction(int(value['decimal']))
    return Fraction(int(value['numerator']), int(value['denominator']))


def _inside_edge(exact, closed, lower):
    """Round toward the interval, including the nearest interior value for an open edge."""
    try:
        approximation = float(exact)
    except OverflowError:
        approximation = -math.inf if exact < 0 else math.inf
    if math.isinf(approximation):
        toward_interior = (approximation < 0) == lower
        return math.nextafter(approximation, 0.) if toward_interior else None
    rounded = Fraction.from_float(approximation)
    if (rounded < exact if lower else rounded > exact) or (rounded == exact and not closed):
        approximation = math.nextafter(approximation, math.inf if lower else -math.inf)
    return approximation if math.isfinite(approximation) else None


def _clip(edge, closed, limit, lower):
    if limit is not None and (edge is None or (limit > edge if lower else limit < edge)):
        return limit, True
    return edge, closed


def graph_grid(source, authority, maximum_samples, window=None):
    from piecewise_partition_v1 import endpoint, partition
    from piecewise_program_v1 import _policy_budget
    from finite_polynomial_program_v1 import fail
    """Return separate grids for each intersection of defined, admitted and requested domains."""
    budget = _policy_budget(source)
    if type(maximum_samples) is not int or not 1 <= maximum_samples <= min(4096, budget['max_samples']):
        fail('EvaluationBudget', 'Graph coordinates exceed the stored sample allowance')
    lo = hi = None
    if window is not None:
        if (type(window) not in (list,tuple) or len(window) != 2
                or any(type(x) is not float or not math.isfinite(x) for x in window)
                or window[1] < window[0]):
            fail('GraphWindow', 'Choose finite, ordered binary64 bounds for the graph window')
        lo, hi = map(Fraction.from_float, window)
    proof = partition(source, authority, maximum_work=min(1000000,budget['max_primitive_work']))
    nodes = {node['id']:node for node in source['definition']['nodes']}
    slots = {}
    for index, node_id in enumerate(nodes[source['definition']['root_node_id']]['children']):
        slots.setdefault(node_id,index)
    intervals = []
    for ordinal,row in enumerate(proof['intervals']):
        if not row['admitted_evaluation'] or row['requested_query_or_sample'] is False:
            continue
        left,left_closed = _clip(_bound(row['lower']),row['lower_closed'],lo,True)
        right,right_closed = _clip(_bound(row['upper']),row['upper_closed'],hi,False)
        if left is None or right is None:
            fail('GraphWindow','An unbounded component requires an explicit finite graph window')
        if left > right or (left == right and not (left_closed and right_closed)):
            continue
        first,last = _inside_edge(left,left_closed,True),_inside_edge(right,right_closed,False)
        if first is None or last is None or first > last:
            fail('GraphResolution','A selected nonempty component contains no binary64 coordinate')
        selected = dict(lower=endpoint(left,'negative_infinity'),lower_closed=left_closed,
                        upper=endpoint(right,'positive_infinity'),upper_closed=right_closed)
        intervals.append((ordinal,row,first,last,selected))
    if not intervals:
        fail('GraphDomain','The graph window contains no admitted component')
    counts = [1 if first == last else 2 for _,_,first,last,_ in intervals]
    if sum(counts) > maximum_samples:
        fail('EvaluationBudget','The graph allowance cannot cover every selected component')
    expandable = [i for i,(_,_,a,b,_) in enumerate(intervals) if a<b]
    if expandable:
        share, remainder = divmod(maximum_samples-sum(counts),len(expandable))
        for rank,i in enumerate(expandable):
            counts[i] += share + int(rank < remainder)
    components = []
    for count,(ordinal,row,first,last,selected) in zip(counts,intervals,strict=True):
        left,right = Fraction.from_float(first),Fraction.from_float(last)
        coordinates = [first]
        for i in range(1,count-1):
            candidate = float(left + (right-left)*i/(count-1))
            if coordinates[-1] < candidate < last:
                coordinates.append(candidate)
        if first < last:
            coordinates.append(last)
        components.append(dict(interval_index=ordinal,branch_index=slots[row['branch_node_id']],
            branch_id=row['branch_id'],branch_node_id=row['branch_node_id'],value_node_id=row['value_node_id'],
            predicate_node_id=row['predicate_node_id'],sample_interval=selected,coordinates=coordinates))
    authority.assert_current()
    return dict(schema='gxtxt.math.piecewise-graph-grid.v1',partition=proof,components=components,
                coordinate_count=sum(len(row['coordinates']) for row in components),
                sample_allowance=maximum_samples,window=window)
