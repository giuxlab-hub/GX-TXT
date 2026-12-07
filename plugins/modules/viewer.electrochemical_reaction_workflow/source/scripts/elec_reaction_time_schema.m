function schema=elec_reaction_time_schema(key,schema)
% Declare physical elapsed-time meaning separately from numeric representation.
% SPDX-License-Identifier: GPL-3.0-or-later
  if !any(strcmp(key,{'time_s','time_min'})),return;endif
  expected='s';if strcmp(key,'time_min'),expected='min';endif
  if !strcmp(schema.value_kind,'number')||!strcmp(schema.unit,expected)
    error('Reaction:TimeSchema','Known elapsed-time coordinate requires its unchanged numeric source unit');
  endif
  schema.semantic_role='elapsed_time';schema.semantic_source='plugin';
  schema.semantic_reason='Elapsed-time coordinate from unchanged model integration schedule';
  schema.coordinate_role='coordinate';schema.time_reference='elapsed';schema.time_origin='';
endfunction
