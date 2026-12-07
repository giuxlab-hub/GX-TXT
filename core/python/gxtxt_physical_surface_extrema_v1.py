"""Determine the extrema of the admitted fixed-gain voltage Function on a closed rectangle."""
# SPDX-License-Identifier: GPL-3.0-or-later
from fractions import Fraction


def rectangle_extrema(sampled):
    """Return exact response values and all their locations, alongside the four Numeric evaluations."""
    read = sampled.admitted
    source, proof = sampled['dataset'], sampled['receipt']
    context = read.context
    owner = getattr(context, 'read_owner', context.owner)
    recipe, domain = owner.recompose_request(read.source)
    parameters = recipe['parameters']
    if (source['provider_id'] != 'function.physical_surface_v1' or
            recipe['expression'] != 'x*(1+a*y)' or recipe['predictor_ids'] != ['x', 'y'] or
            recipe['predictor_units'] != ['V', '1'] or recipe['response_unit'] != 'V' or
            len(parameters) != 1 or parameters[0]['id'] != 'a' or parameters[0]['unit'] != '1' or
            parameters[0]['fixed'] != 1 or not proof['registered_execution_performed'] or
            proof['source_bounds_xy'] != domain or proof['query_count'] != 4):
        raise ValueError('Rectangle extrema require the admitted fixed-gain bilinear voltage Function.')

    axes = [sampled.arrays[k].ravel() for k in ('x', 'y')]
    x, y = axes
    values = sampled.arrays['z']
    if (len(x) != 2 or len(y) != 2 or values.shape != (2, 2) or
            sampled['samples']['dimension_ids'] != ['y', 'x']):
        raise ValueError('The sampled rectangle must contain two X bounds and two Y bounds.')

    # Each coordinate and the fixed parameter are exact dyadic rationals in the declared model.
    # A bilinear value is a convex combination of the four corners, with nonnegative
    # weights. In the interior all four weights are positive; on an edge only two are.
    gain = Fraction.from_float(float(parameters[0]['initial']))
    exact, corners = {}, {}
    for row, yy in enumerate(y):
        for col, xx in enumerate(x):
            name = f'x{col}_y{row}'
            exact[name] = Fraction.from_float(float(xx)) * (1 + gain * Fraction.from_float(float(yy)))
            corners[name] = dict(x=float(xx), y=float(yy), evaluated_z=float(values[row, col]))

    edges = {'x_lower': ('x0_y0', 'x0_y1'), 'x_upper': ('x1_y0', 'x1_y1'),
             'y_lower': ('x0_y0', 'x1_y0'), 'y_upper': ('x0_y1', 'x1_y1')}

    def locus(value):
        names = [name for name, z in exact.items() if z == value]
        return dict(numerator=str(value.numerator), denominator=str(value.denominator),
                    corners=names, edges=[key for key, ends in edges.items() if all(p in names for p in ends)],
                    entire_rectangle=len(names) == 4)

    return dict(schema='gxtxt.mathematics.bilinear-rectangle-extrema.v1', dataset=source, sampling=proof,
                x_bounds=[float(v) for v in x], y_bounds=[float(v) for v in y],
                whole_declared_domain=all(list(axis) == bounds for axis, bounds in zip(axes, domain)),
                corners=corners, minimum=locus(min(exact.values())), maximum=locus(max(exact.values())))
