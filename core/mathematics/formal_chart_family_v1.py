"""Select a source-declared, discrete formal chart family without evaluating it."""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy


class ChartSelectionError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def select(chart, regime_symbol, recipe):
    """Require an explicit original enum member and an exact chart quantity/Unit."""
    if type(recipe) is not dict or set(recipe) != {'regime', 'family'}:
        raise ChartSelectionError('ChartSelection', 'Select an explicit regime and one source chart family')
    member = recipe['regime']
    if (type(member) is not dict or set(member) != {'kind', 'value_id'}
            or member['kind'] != 'enum_member' or type(member['value_id']) is not str):
        raise ChartSelectionError('ChartRegime', 'The regime requires an explicit finite-enum member')
    members = [item['value_id'] for item in regime_symbol['type']['members']]
    if members != [item['id'] for item in chart['regimes']] or len(set(members)) != len(members):
        raise ChartSelectionError('ChartSource', 'The installed enum and chart membership differ')
    if member['value_id'] not in members:
        raise ChartSelectionError('ChartRegime', 'Unknown source chart regime')
    row = chart['regimes'][members.index(member['value_id'])]
    family = recipe['family']
    if type(family) is not dict or set(family) != {'quantity', 'unit', 'value'}:
        raise ChartSelectionError('ChartFamily', 'The family requires exactly a quantity, Unit and value')
    if family['quantity'] != row['family_parameter'] or family['unit'] != row['family_unit']:
        raise ChartSelectionError('ChartFamilyUnit', 'That conditioning quantity or Unit belongs to a different chart')
    if type(family['value']) is not int or family['value'] not in row['family_values']:
        raise ChartSelectionError('ChartFamily', 'The value is not a labelled family in this source chart')
    return deepcopy(row)
