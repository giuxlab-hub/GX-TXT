% Evaluate the admitted coordinate powers and fold in declared visit order.
% SPDX-License-Identifier: GPL-3.0-or-later
function out = gxtxt_numeric_geometric_prefix_v1(x, columns, visit, plan, terms_only)
  if (nargin < 5), terms_only = false; endif
  started = tic();
  identities = {'coordinate_symbol', 'index_symbol', 'output_symbol', 'term_node', ...
                'policy_id', 'binder_id', 'convergence_claim_id'};
  require_fields(plan, [identities, {'input_unit', 'output_unit', 'column_indices', ...
                'visit_indices', 'empty_policy', 'limits'}], {'empty_identity'});
  for name = identities
    value = plan.(name{1});
    if (!ischar(value) || !isrow(value) || numel(value) > 128 || ...
        isempty(regexp(value, '^[A-Za-z][A-Za-z0-9_.:-]{0,127}$', 'once')))
      refuse('Each source identity must be an explicit identifier.');
    endif
  endfor
  if (!isequal(plan.input_unit, '1') || !isequal(plan.output_unit, '1'))
    refuse('The geometric prefix requires the dimensionless Unit 1.');
  endif
  limits = plan.limits;
  require_fields(limits, {'max_terms', 'max_coordinates', 'max_primitive_work', ...
                 'max_retained_bytes', 'timeout_ms'}, {});
  cap(1, limits.timeout_ms, 30000);
  n = numel(x);
  count = numel(columns);
  cap(n, limits.max_coordinates, 4096);
  cap(count, limits.max_terms, 4096);
  elements = n * count;
  work = 2 * elements + n;
  % Bound the planned numeric payload of the operands and result, as in the
  % source compiler. The estimate excludes process and allocator overhead.
  reserved = 8 * (4 * elements + 2 * count + 3 * n);
  if (terms_only), reserved += 16*elements; endif
  cap(work, limits.max_primitive_work, 100000000);
  cap(reserved, limits.max_retained_bytes, 8388608);
  if (elements > 1048576)
    refuse('The geometric prefix exceeds the ordered reduction shape limit.');
  endif
  if (!isa(x, 'double') || !isreal(x) || issparse(x) || !isvector(x) || ...
      isempty(x) || any(!isfinite(x(:))))
    refuse('Queries must be a nonempty finite binary64 coordinate vector.');
  endif
  x = x(:);
  columns = indices(columns, count);
  visit = indices(visit, count);
  if (!isequal(columns, indices(plan.column_indices, count)) || ...
      !isequal(visit, indices(plan.visit_indices, count)))
    refuse('The numerical operands must preserve the plan column and visit indices.');
  endif
  if (numel(unique(columns)) != count || !isequal(sort(columns), sort(visit)))
    refuse('The visits must permute the distinct physical column indices.');
  endif

  if (terms_only && (!count || !isequal(columns, visit)))
    refuse('Selected terms require a nonempty ordered list of distinct indices.');
  endif
  reducer = struct('term_unit', plan.output_unit, 'output_unit', plan.output_unit, ...
                   'quantity_semantics', 'linear', 'empty_policy', plan.empty_policy);
  if (isfield(plan, 'empty_identity'))
    reducer.empty_identity = plan.empty_identity;
  endif
  gxtxt_numeric_sum_empty_policy_v1(reducer, count, plan.output_unit);
  reducer.limits = struct('max_coordinates', n, 'max_terms', count, ...
                         'max_additions', elements, 'max_result_bytes', 8 * (2*n + 2*count));
  check_deadline(started, limits.timeout_ms);
  if (count)
    % Keep both operands elementwise, including negative-zero base payloads.
    powered = gxtxt_numeric_v1('array_binary', 'power', repmat(x, 1, count), repmat(columns, n, 1));
    terms = powered.values;
  else
    terms = zeros(n, 0);
    reducer.empty_coordinate_count = n;
  endif
  check_deadline(started, limits.timeout_ms);
  if (terms_only)
    if (any(!isfinite(terms(:)))), refuse('A selected geometric term is nonfinite.'); endif
    out = struct('schema','gxtxt.finite-polynomial.binary64-terms.v1','xq',x, ...
        'indices',columns(:),'formed_terms',terms(:),'values',terms(:), ...
        'coordinate_unit',plan.input_unit,'unit',plan.output_unit,'term_unit',plan.output_unit, ...
        'primitive_work',work,'reserved_numeric_bytes',reserved, ...
        'error_scope','term_formation_and_output_conversion_unbounded_no_addition_performed');
    return
  endif
  folded = gxtxt_numeric_bounded_indexed_sum_v1(terms, columns, visit, reducer);
  check_deadline(started, limits.timeout_ms);

  out = struct('schema', 'gxtxt.geometric-prefix.binary64-result.v1', 'xq', x, ...
      'values', folded.values, 'coordinate_unit', plan.input_unit, 'unit', plan.output_unit, ...
      'term_unit', plan.output_unit, 'summed_terms', folded.values, ...
      'absolute_addition_roundoff_bound', folded.absolute_roundoff_bound, 'bound_unit', plan.output_unit, ...
      'column_indices', columns, 'visit_indices', visit, 'term_count', count, 'coordinate_count', n, ...
      'primitive_work', work, 'reserved_numeric_bytes', reserved, ...
      'error_scope', 'ordered_additions_of_delivered_terms_before_output_conversion');
endfunction

function require_fields(value, required, optional)
  if (!isstruct(value) || !isscalar(value) || !all(isfield(value, required)) || ...
      !isempty(setdiff(fieldnames(value), [required, optional])))
    refuse('The geometric prefix plan must contain exactly its declared fields.');
  endif
endfunction

function out = indices(value, count)
  if (!isa(value, 'double') || !isreal(value) || issparse(value) || ...
      !(isvector(value) || isequal(size(value), [0, 0])) || numel(value) != count || ...
      any(!isfinite(value(:))) || any(value(:) != fix(value(:))) || ...
      any(value(:) < 0 | value(:) > flintmax()))
    refuse('Prefix indices must be exact nonnegative binary64 integers.');
  endif
  out = reshape(value, 1, count);
endfunction

function cap(actual, limit, ceiling)
  if (!isa(limit, 'double') || !isscalar(limit) || !isreal(limit) || !isfinite(limit) || ...
      limit != fix(limit) || limit < 0 || limit > ceiling || actual > limit)
    refuse('The geometric prefix exceeds a numerical allowance.');
  endif
endfunction

function check_deadline(started, timeout_ms)
  if (toc(started) * 1000 >= timeout_ms)
    refuse('The geometric prefix numerical wall-time allowance expired.');
  endif
endfunction

function refuse(message)
  error('GXTXT:Numeric:GeometricPrefix', '%s', message);
endfunction
