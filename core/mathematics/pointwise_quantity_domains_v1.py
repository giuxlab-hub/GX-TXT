"""Common one-dimensional support of two admitted physical Functions."""
# SPDX-License-Identifier: GPL-3.0-or-later
from collections import defaultdict
from copy import deepcopy

from ordered_scalar_v1 import OrderedRealContext


def _scalar_signature(source):
    axes = {}
    for role in ('free_input', 'output'):
        selected = [row for row in source['symbols'] if row['role'] == role]
        if len(selected) != 1:
            raise ValueError('Pointwise addition requires one independent coordinate and one response.')
        symbol = selected[0]
        typ = symbol['type']
        if typ['kind'] != 'scalar' or typ['number_kind'] != 'real' or typ['shape']:
            raise ValueError('Pointwise addition requires scalar real operands.')
        axes[role] = (symbol['id'], typ['unit'])
    if source['definition']['output_symbol_ids'] != [axes['output'][0]]:
        raise ValueError('The declared output must identify its original response.')
    return axes


def _intersect(slot, sources, signatures, output_symbol):
    order = OrderedRealContext()
    endpoints = {}
    events = defaultdict(list)
    # Each region is an outer interval minus the union of its exclusions.
    # The two counters track outer and excluded coverage at the current position.
    regions = []
    for side, (source, signature) in enumerate(zip(sources, signatures)):
        coordinate, unit = signature['free_input']
        domain = source['domains'][slot]
        if (domain['status'] != 'available' or domain['coordinate_order'] != [coordinate]
                or len(domain['coordinates']) != 1 or domain['coordinates'][0]['unit'] != unit
                or domain['coordinates'][0]['symbol_id'] != coordinate
                or domain['representation']['kind'] != 'cartesian_regions'):
            raise ValueError('Pointwise addition requires the original Cartesian coordinate and its available '+slot+' domain.')
        for region in domain['representation']['regions']:
            index = len(regions)
            counts = [0, 0]
            regions.append((side, counts))
            for kind, box in [(0,region), *((1,hole) for hole in region['exclusions'])]:
                intervals = box['intervals']
                if len(intervals) != 1 or intervals[0]['symbol_id'] != coordinate:
                    raise ValueError('A pointwise interval must identify its original independent coordinate.')
                interval = intervals[0]
                bounds = []
                for key, infinity in (('lower','negative_infinity'),('upper','positive_infinity')):
                    raw = interval[key]
                    if raw['kind'] == 'finite':
                        value = order.value(raw['value'])
                        endpoints.setdefault(value, raw)
                        bounds.append(value)
                    elif raw['kind'] == infinity:
                        bounds.append(None)
                    else:
                        raise ValueError('Unexpected pointwise interval endpoint.')
                lower, upper = bounds
                lc, uc = interval['lower_closed'], interval['upper_closed']
                if lower is not None and upper is not None:
                    if lower > upper:
                        raise ValueError('A pointwise interval is reversed.')
                    if lower == upper and not (lc and uc):
                        continue
                # Deltas from the open span to the point, then from the point
                # to the next open span. This retains singletons and open ends.
                if lower is None:
                    counts[kind] += 1
                else:
                    events[lower].append((index, kind, int(lc), int(not lc)))
                if upper is not None:
                    events[upper].append((index, kind, -int(not uc), -int(uc)))

    def included(counts):
        return bool(counts[0] and not counts[1])

    coverage = [0, 0]
    for side, counts in regions:
        coverage[side] += included(counts)
    start = ({'kind':'negative_infinity'},False) if all(coverage) else None
    result = []

    def close(upper, closed):
        lower, lower_closed = start
        result.append(dict(intervals=[dict(symbol_id=output_symbol,lower=deepcopy(lower),
                           upper=deepcopy(upper),lower_closed=lower_closed,upper_closed=closed)],exclusions=[]))

    for value in sorted(events):
        boundary = endpoints[value]
        for phase in (2,3):
            previous = all(coverage)
            for event in events[value]:
                index, kind = event[:2]
                side, counts = regions[index]
                was_inside = included(counts)
                counts[kind] += event[phase]
                coverage[side] += int(included(counts)) - int(was_inside)
            current = all(coverage)
            if previous and not current:
                close(boundary, phase == 3)
                start = None
            elif current and not previous:
                start = (boundary, phase == 2)
    if start is not None:
        close({'kind':'positive_infinity'},False)
    if not result:
        raise ValueError('The operands have no common '+slot+' coordinates.')
    return dict(kind='cartesian_regions', regions=result)


def pointwise_support(left, right, output_symbol):
    """Bind the two admitted independent variables to one common coordinate.

    Both source values keep their original physical units. This profile
    supports identical linear coordinate and response units. All operand
    validation, immutable revision capture and publication belong to the caller.
    """
    sources = (left, right)
    signatures = tuple(_scalar_signature(source) for source in sources)
    if left['unit_context'] != right['unit_context']:
        raise ValueError('The two operands require a common authenticated Unit context.')
    for role in ('free_input', 'output'):
        units = [signature[role][1] for signature in signatures]
        if units[0] != units[1] or units[0]['quantity_semantics'] != 'linear':
            raise ValueError('Pointwise addition requires matching linear units for the '+role+'.')
    return {slot:_intersect(slot,sources,signatures,output_symbol)
            for slot in ('definition','admitted_evaluation')}
