% Evaluate a compiled finite polynomial DAG in binary64 and fold in the declared order.
% SPDX-License-Identifier: GPL-3.0-or-later
function out = gxtxt_numeric_dense_polynomial_v1(x, columns, visit, plan, terms_only)
  if (nargin < 5), terms_only = false; endif
  fields = {'schema','node_ids','instructions','input_unit','term_unit','output_unit', ...
            'output_scale','empty_policy','max_terms','max_coordinates','max_primitive_work','max_retained_bytes','timeout_ms'};
  fields = [fields, {'coefficient_origins','coefficient_lengths','coefficient_values'}];
  if (!isstruct(plan) || !isscalar(plan) || !all(isfield(plan, fields)) || ...
      !isequal(plan.schema, 'gxtxt.finite-polynomial.binary64-program.v2') || ...
      !isempty(setdiff(fieldnames(plan),[fields,{'empty_identity'}])))
    refuse('Invalid indexed finite polynomial program.');
  endif
  if (!isa(x,'double') || !isreal(x) || issparse(x) || !isvector(x) || isempty(x) || any(!isfinite(x(:))))
    refuse('Queries must be a nonempty finite binary64 coordinate vector.');
  endif
  x = x(:);
  cap(1,plan.timeout_ms,30000);
  started = tic();
  n = numel(x);
  cap(n,plan.max_coordinates,4096);
  count = numel(columns);
  cap(count,plan.max_terms,4096);
  if (n * count > 1048576)
    refuse('The finite sum exceeds the original reduction operation limit.');
  endif
  gxtxt_numeric_sum_empty_policy_v1(plan, count, plan.term_unit);
  columns = indices(columns,count);
  visit = indices(visit,count);
  if (!isequal(sort(columns),sort(visit)) || numel(unique(columns)) != count)
    refuse('Visit and column indices must identify the same distinct integers.');
  endif
  if (terms_only && (!count || !isequal(columns, visit)))
    refuse('Selected terms require a nonempty ordered list of distinct indices.');
  endif
  code = plan.instructions;
  if (!isa(code,'double') || !isreal(code) || issparse(code) || !ismatrix(code) || size(code,2) != 6 || ...
      rows(code) < 1 || rows(code) > 8191 || any(!isfinite(code(:))))
    refuse('The numeric instruction table must have six finite columns.');
  endif
  if (!ischar(plan.node_ids) || !isrow(plan.node_ids) || numel(plan.node_ids) > 8191*129)
    refuse('The source node identities are invalid.');
  endif
  ids = strsplit(plan.node_ids,char(10),'collapsedelimiters',false);
  if (numel(ids) != rows(code) || numel(unique(ids)) != numel(ids) || ...
      any(cellfun(@isempty,regexp(ids,'^[A-Za-z][A-Za-z0-9_.:-]{0,127}$','once'))))
    refuse('Each program row must name a distinct source node.');
  endif
  % The compiler uses one-based child rows in topological order. The final
  % row is the complete term. No arbitrary expression or callback is executed.
  used = false(rows(code),1);
  binary_nodes = 0;
  lookup_nodes = 0;
  origins = plan.coefficient_origins;
  lengths = plan.coefficient_lengths;
  coefficients = plan.coefficient_values;
  table_count = numel(origins);
  coefficient_count = numel(coefficients);
  if (!isa(origins,'double') || !isreal(origins) || issparse(origins) || !isvector(origins) || ...
      table_count == 0 || table_count > rows(code) || any(!isfinite(origins(:))) || ...
      any(origins(:) != fix(origins(:))) || any(abs(origins(:)) > flintmax()) || ...
      !isa(lengths,'double') || !isreal(lengths) || issparse(lengths) || !isvector(lengths) || ...
      numel(lengths) != table_count || any(!isfinite(lengths(:))) || ...
      any(lengths(:) != fix(lengths(:))) || any(lengths(:) < 1 | lengths(:) > 65536) || ...
      !isa(coefficients,'double') || !isreal(coefficients) || issparse(coefficients) || ...
      !isvector(coefficients) || coefficient_count != sum(lengths(:)) || any(!isfinite(coefficients(:))))
    refuse('Invalid finite coefficient tables.');
  endif
  lengths = lengths(:);
  starts = cumsum([1; lengths(1:end-1)]);
  for t = 1:table_count
    if (origins(t) > flintmax() - (lengths(t)-1) || ...
        (count && (min(columns) < origins(t) || max(columns)-origins(t) >= lengths(t))))
      refuse('A scientific column lies outside its declared coefficient axis.');
    endif
  endfor
  for k = 1:rows(code)
    op = code(k,1); left = code(k,2); right = code(k,3);
    binary = (op >= 6 && op <= 8);
    if (op != fix(op) || op < 1 || op > 9 || left != fix(left) || right != fix(right) || ...
        left < 0 || right < 0 || left >= k || right >= k || ...
        (op <= 3 && (left != 0 || right != 0)) || ...
        (op >= 4 && (left == 0 || binary != (right != 0))) || ...
        (op != 3 && op != 9 && code(k,4) != 0) || any(code(k,5:6) <= 0) || ...
        (!binary && any(code(k,5:6) != 1)))
      refuse('Malformed polynomial instruction or operand conversion.');
    endif
    if (op == 9)
      t = code(k,4);
      if (t != fix(t) || t < 1 || t > table_count || code(left,1) != 2)
        refuse('A coefficient lookup requires its lexical index and a declared table.');
      endif
      lookup_nodes += 1;
    endif
    if (left), used(left) = true; endif
    if (right), used(right) = true; endif
    binary_nodes += binary;
  endfor
  if (numel(unique(code(code(:,1)==9,4))) != table_count)
    refuse('Each coefficient table must be referenced by a source lookup.');
  endif
  if (!all(used(1:end-1)))
    refuse('The program has nodes outside its declared result.');
  endif
  root = fullfile(fileparts(mfilename('fullpath')),'..','..','..','..','..');
  addpath(fullfile(root,'core/octave/units'),fullfile(root,'core/octave/io'));
  checked_unit(plan.input_unit);
  term_unit = checked_unit(plan.term_unit);
  output_unit = checked_unit(plan.output_unit);
  if (!isequal(orderfields(term_unit.dims),orderfields(output_unit.dims)) || !isa(plan.output_scale,'double') || ...
      !isscalar(plan.output_scale) || !isreal(plan.output_scale) || !isfinite(plan.output_scale) || plan.output_scale <= 0)
    refuse('The output requires a compatible original linear Unit conversion.');
  endif
  if (plan.output_scale != term_unit.scale / output_unit.scale)
    refuse('The output conversion disagrees with the original Unit plans.');
  endif
  work = coefficient_count + n * (count * (rows(code) + 2*binary_nodes + lookup_nodes + 1) + 1);
  cap(work,plan.max_primitive_work,100000000);
  % Reserve the input programs and result vectors once and bound a live
  % coordinate block separately. This accounts for numeric payload, not the
  % Octave allocator, native libraries, or process-wide RSS.
  fixed = 8 * (numel(code) + 4*count + 5*n + coefficient_count + 3*table_count);
  row_bytes = 8 * (rows(code) + count + 20);
  if (terms_only)
    % Keep the formed terms and their output-Unit conversions. No reduction.
    fixed += 16*n*count;
  endif
  cap(fixed + row_bytes,plan.max_retained_bytes,8388608);
  block = min(n,floor((plan.max_retained_bytes-fixed)/row_bytes));
  if (terms_only), formed = zeros(n,count); endif
  reduced = zeros(n,1);
  bound = zeros(n,1);
  reducer = struct('term_unit',plan.term_unit,'output_unit',plan.term_unit, ...
      'quantity_semantics','linear','empty_policy',plan.empty_policy);
  if (isfield(plan,'empty_identity')), reducer.empty_identity = plan.empty_identity; endif
  for first = 1:block:n
    take = min(block,n-first+1);
    active = first:first+take-1;
    terms = zeros(take,count);
    stack = zeros(take,rows(code));
    for column = 1:count
      for k = 1:rows(code)
        if (mod(k-1,64)==0 && toc(started)*1000 >= plan.timeout_ms)
          refuse('The finite sum exceeded its numerical wall-time allowance.');
        endif
        op = code(k,1);
        switch (op)
          case 1, value = x(active);
          case 2, value = columns(column);
          case 3, value = code(k,4);
          case 4, value = stack(:,code(k,2));
          case 5, value = -stack(:,code(k,2));
          case 9
            t = code(k,4);
            offset = columns(column) - origins(t);
            value = coefficients(starts(t)+offset);
          otherwise
            left = stack(:,code(k,2)) .* code(k,5);
            right = stack(:,code(k,3)) .* code(k,6);
            if (op == 6), value = left + right;
            elseif (op == 7), value = left - right;
            else, value = left .* right;
            endif
        endswitch
        if (any(!isfinite(value(:))))
          error('GXTXT:Numeric:FinitePolynomial','Nonfinite term at source node %s, index %.0f.',ids{k},columns(column));
        endif
        stack(:,k) = value;
      endfor
      terms(:,column) = stack(:,end);
    endfor
    if (terms_only)
      formed(active,:) = terms;
      continue
    endif
    reducer.limits = struct('max_coordinates',take,'max_terms',count,'max_additions',take*count, ...
                            'max_result_bytes',8*(2*take+2*count));
    if (!count), reducer.empty_coordinate_count = take; endif
    folded = gxtxt_numeric_bounded_indexed_sum_v1(terms,columns,visit,reducer);
    reduced(active) = folded.values;
    bound(active) = folded.absolute_roundoff_bound;
  endfor
  if (terms_only)
    scaled = formed .* plan.output_scale;
    if (toc(started)*1000 >= plan.timeout_ms), refuse('The numerical wall-time allowance expired.'); endif
    if (any(!isfinite(scaled(:)))), refuse('The final original Unit conversion overflowed.'); endif
    out = struct('schema','gxtxt.finite-polynomial.binary64-terms.v1','xq',x, ...
        'indices',columns(:),'formed_terms',formed(:),'values',scaled(:), ...
        'coordinate_unit',plan.input_unit,'unit',plan.output_unit,'term_unit',plan.term_unit, ...
        'primitive_work',work,'reserved_numeric_bytes',fixed+row_bytes*block, ...
        'error_scope','term_formation_and_output_conversion_unbounded_no_addition_performed');
    return
  endif
  scaled = reduced .* plan.output_scale;
  if (toc(started)*1000 >= plan.timeout_ms), refuse('The numerical wall-time allowance expired.'); endif
  if (any(!isfinite(scaled))), refuse('The final original Unit conversion overflowed.'); endif
  out = struct('schema','gxtxt.finite-polynomial.binary64-result.v1','xq',x,'values',scaled, ...
      'coordinate_unit',plan.input_unit,'unit',plan.output_unit,'term_unit',plan.term_unit, ...
      'summed_terms',reduced,'absolute_addition_roundoff_bound',bound,'bound_unit',plan.term_unit, ...
      'column_indices',columns,'visit_indices',visit,'term_count',count,'coordinate_count',n, ...
      'primitive_work',work,'reserved_numeric_bytes',fixed+row_bytes*block, ...
      'error_scope','ordered_additions_of_delivered_terms_before_output_conversion');
endfunction

function unit = checked_unit(id)
  if (!ischar(id) || !isrow(id) || isempty(id) || numel(id)>128 || !strcmp(id,strtrim(id)))
    refuse('An explicit linear Unit identifier is required.');
  endif
  unit = gxtxt_unit_parse(id);
  if (!strcmp(unit.kind,'linear') || !isfinite(unit.scale) || unit.scale<=0 || ...
      any(!isfinite(cell2mat(struct2cell(unit.dims)))))
    refuse('This finite polynomial requires a linear Unit.');
  endif
endfunction

function result = indices(value,count)
  if (!isa(value,'double') || !isreal(value) || issparse(value) || ...
      !(isvector(value) || isequal(size(value),[0,0])) || numel(value)!=count || ...
      any(!isfinite(value(:))) || any(value(:)!=fix(value(:))) || any(abs(value(:))>flintmax()))
    refuse('Each index must be an exact binary64 integer.');
  endif
  result = reshape(value,1,count);
endfunction

function cap(actual,limit,ceiling)
  if (!isa(limit,'double') || !isscalar(limit) || !isreal(limit) || !isfinite(limit) || ...
      limit!=fix(limit) || limit<0 || limit>ceiling || actual>limit)
    refuse('The finite polynomial exceeds its bounded numerical allowance.');
  endif
endfunction

function refuse(message)
  error('GXTXT:Numeric:FinitePolynomial',message);
endfunction
