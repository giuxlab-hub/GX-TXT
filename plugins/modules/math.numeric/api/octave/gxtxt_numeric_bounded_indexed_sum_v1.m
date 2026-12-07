% Fold delivered binary64 terms in declared index order, independently at each coordinate.
% SPDX-License-Identifier: GPL-3.0-or-later
function out = gxtxt_numeric_bounded_indexed_sum_v1(terms, column_indices, visit_indices, plan)
  if (!isa(terms, 'double') || !isreal(terms) || !ismatrix(terms) || issparse(terms))
    fail('Terms must be a dense real binary64 coordinate-by-index matrix.');
  endif
  [coordinates, count] = size(terms);
  require_fields(plan, {'term_unit', 'output_unit', 'quantity_semantics', 'limits', 'empty_policy'}, ...
                 {'empty_identity', 'empty_coordinate_count'});
  require_fields(plan.limits, {'max_coordinates', 'max_terms', 'max_additions', 'max_result_bytes'}, {});
  % The established typed transport represents its explicit empty operand as
  % 0-by-0. A caller can supply the otherwise unavailable coordinate dimension.
  if (isfield(plan, 'empty_coordinate_count'))
    declared = plan.empty_coordinate_count;
    if (count != 0 || !isequal(plan.empty_policy, 'unit_typed_additive_identity') || ...
        !isa(declared, 'double') || !isreal(declared) || !isscalar(declared) || ...
        !isfinite(declared) || declared != fix(declared) || declared < 1 || declared > 4096 || ...
        (coordinates != 0 && coordinates != declared))
      fail('An empty coordinate count must match the typed empty range and its shape.');
    endif
    coordinates = declared;
  endif
  require_limit(coordinates, plan.limits.max_coordinates, 4096, 1);
  require_limit(count, plan.limits.max_terms, 4096, 0);
  require_limit(coordinates * count, plan.limits.max_additions, 1048576, 0);
  result_bytes = 8 * (2 * coordinates + 2 * count);
  require_limit(result_bytes, plan.limits.max_result_bytes, 131072, 0);
  column_indices = exact_indices(column_indices, count);
  visit_indices = exact_indices(visit_indices, count);
  if (numel(unique(column_indices)) != count || numel(unique(visit_indices)) != count)
    fail('Column and visit indices must each be unique.');
  endif
  [present, positions] = ismember(visit_indices, column_indices);
  if (!all(present))
    fail('Visit order must cover the exact supplied column indices.');
  endif

  % An outer model owner binds the Unit Registry context and the exact binder.
  % This operation accepts terms already expressed in one common linear unit.
  if (!text_id(plan.term_unit) || !text_id(plan.output_unit) || ...
      !isequal(plan.quantity_semantics, 'linear') || !strcmp(plan.term_unit, plan.output_unit))
    fail('Terms and output require the same explicit linear unit.');
  endif
  root = fullfile(fileparts(mfilename('fullpath')), '..', '..', '..', '..', '..');
  addpath(fullfile(root, 'core/octave/units'), fullfile(root, 'core/octave/io'));
  unit = gxtxt_unit_parse(plan.term_unit);
  if (!strcmp(unit.kind, 'linear') || !isfinite(unit.scale) || unit.scale <= 0 || ...
      any(!isfinite(cell2mat(struct2cell(unit.dims)))))
    fail('The original Unit owner must recognize a finite linear scale and dimensions.');
  endif
  gxtxt_numeric_sum_empty_policy_v1(plan, count, plan.output_unit);

  values = zeros(coordinates, 1);
  error_bound = zeros(coordinates, 1);
  for position = positions
    term = terms(:, position);
    if (any(!isfinite(term)))
      fail('A delivered term is nonfinite.');
    endif
    next = values + term;
    if (any(!isfinite(next)))
      fail('A declared-order intermediate sum overflowed binary64.');
    endif
    % FastTwoSum recovers the signed local roundoff if |large| >= |small|.
    % This witness leaves the delivered left-to-right rounding unchanged.
    large = values;
    small = term;
    exchange = abs(small) > abs(large);
    large(exchange) = term(exchange);
    small(exchange) = values(exchange);
    local = abs(small - (next - large));
    changed = local > 0;
    if (any(changed))
      combined = error_bound(changed) + local(changed);
      % One outward spacing covers possible downward rounding of this bound.
      error_bound(changed) = combined + eps(combined);
    endif
    values = next;
  endfor
  out = struct('schema', 'gxtxt.bounded_indexed_sum.v1', 'values', values, ...
               'absolute_roundoff_bound', error_bound, 'unit', plan.output_unit, ...
               'column_indices', column_indices, 'visit_indices', visit_indices, ...
               'term_count', count, 'coordinate_count', coordinates, ...
               'additions', count * coordinates, 'numeric_result_bytes', result_bytes, ...
               'method', 'declared_order_binary64', 'error_scope', 'addition_of_delivered_terms');
endfunction

function require_fields(value, required, optional)
  if (!isstruct(value) || !isscalar(value) || !all(isfield(value, required)) || ...
      !isempty(setdiff(fieldnames(value), [required, optional])))
    fail('The reduction plan must provide exactly its declared fields.');
  endif
endfunction

function require_limit(actual, limit, ceiling, floor_value)
  if (!isnumeric(limit) || !isreal(limit) || !isscalar(limit) || !isfinite(limit) || ...
      limit != fix(limit) || limit < floor_value || limit > ceiling || ...
      actual < floor_value || actual > limit)
    fail('The reduction exceeds an admitted work, shape or result budget.');
  endif
endfunction

function indices = exact_indices(indices, count)
  if (!isa(indices, 'double') || !isreal(indices) || issparse(indices) || ...
      !(isvector(indices) || isequal(size(indices), [0, 0])) || numel(indices) != count || ...
      any(!isfinite(indices(:))) || any(indices(:) != fix(indices(:))) || any(abs(indices(:)) > flintmax()))
    fail('Indices must be a bounded vector of exactly representable binary64 integers.');
  endif
  indices = reshape(indices, 1, count);
endfunction

function result = text_id(value)
  result = ischar(value) && isrow(value) && !isempty(strtrim(value)) && ...
           strcmp(value, strtrim(value)) && numel(value) <= 128;
endfunction

function fail(message)
  error('GXTXT:Numeric:BoundedIndexedSum', '%s', message);
endfunction
