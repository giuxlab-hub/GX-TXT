% Verify the shared empty-range contract before evaluating or folding terms.
% SPDX-License-Identifier: GPL-3.0-or-later
function gxtxt_numeric_sum_empty_policy_v1(plan, count, sum_unit)
  if (!ischar(plan.empty_policy) || !isrow(plan.empty_policy) || isempty(plan.empty_policy) || ...
      length(plan.empty_policy) > 128 || !strcmp(plan.empty_policy, strtrim(plan.empty_policy)))
    fail('The empty-range policy must be one text identifier.');
  endif
  switch (plan.empty_policy)
    case 'reject'
      if (count == 0 || isfield(plan, 'empty_identity'))
        fail('Reject-empty policy requires terms and disallows an alternate identity.');
      endif
    case 'unit_typed_additive_identity'
      if (!isfield(plan, 'empty_identity'))
        fail('The additive identity requires an explicitly typed zero.');
      endif
      identity = plan.empty_identity;
      if (!isstruct(identity) || !isscalar(identity) || !isequal(sort(fieldnames(identity)), {'unit'; 'value'}))
        fail('The additive identity requires exactly a unit and a value.');
      endif
      if (!isa(identity.value, 'double') || !isreal(identity.value) || ...
          !isscalar(identity.value) || identity.value != 0 || !isequal(identity.unit, sum_unit))
        fail('The additive identity must be a binary64 zero in the declared output unit.');
      endif
    otherwise
      fail('Unknown empty-range policy.');
  endswitch
endfunction

function fail(message)
  error('GXTXT:Numeric:BoundedIndexedSum', '%s', message);
endfunction
