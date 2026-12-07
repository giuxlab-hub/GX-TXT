% Public Numeric API implementation: consecutive physical windows on an
% irregular, strictly increasing coordinate. State is explicit data only.
% SPDX-License-Identifier: GPL-3.0-or-later
function out = gxtxt_numeric_adaptive_windows_v1(action, varargin)
  switch action
    case 'accumulate'
      if numel(varargin) != 5
        fail('Expected edges, state, time, samples and absolute row offset');
      endif
      out = accumulate(varargin{:});
    case 'finalize'
      if numel(varargin) != 1
        fail('Expected one accumulator state');
      endif
      out = finalize(varargin{1});
    otherwise
      fail('Unknown adaptive window operation');
  endswitch
endfunction

function fail(message)
  error('GXTXT:Numeric:AdaptiveWindows', '%s', message);
endfunction

function x = finite_real(x, label)
  if !isnumeric(x) || !isreal(x) || isempty(x) || any(!isfinite(x(:)))
    fail([label ' must contain finite real numeric values']);
  endif
  if isinteger(x) && any(abs(double(x(:))) >= flintmax)
    fail([label ' contains integers outside the supported exact binary64 range']);
  endif
  x = double(x);
endfunction

function x = scalar_integer(x, label)
  x = finite_real(x, label);
  if !isscalar(x) || x < 0 || x != fix(x) || x >= flintmax
    fail([label ' must be a nonnegative exact integer']);
  endif
endfunction

function e = check_edges(e)
  e = finite_real(e, 'Window edges');
  if !isvector(e) || numel(e) < 2 || numel(e) > 100001
    fail('Supply 2 to 100001 consecutive window edges');
  endif
  e = e(:);
  if any(diff(e) <= 0) || any(!isfinite(diff(e)))
    fail('Window edges must be strictly increasing with finite durations');
  endif
endfunction

function tol = coverage_tolerance(e)
  w = diff(e);
  tol = max(1e-12 .* w, 16 .* eps(max(abs(e(1:end-1)), abs(e(2:end)))));
endfunction

function s = new_state(e, channels)
  n = numel(e)-1;
  s = struct('schema','gxtxt.adaptive_window_accumulator.v1', ...
    'edges',e,'channels',channels,'row_count',0,'source_start',0, ...
    'source_end',0,'previous',zeros(1,channels),'coverage',zeros(n,1), ...
    'segment_count',zeros(n,1),'source_row_first',-ones(n,1), ...
    'source_row_last',-ones(n,1),'minimum',zeros(n,channels), ...
    'maximum',zeros(n,channels),'integral',zeros(n,channels), ...
    'square_integral',zeros(n,channels));
endfunction

function s = check_state(s)
  if !isstruct(s) || !isscalar(s)
    fail('Expected an adaptive window accumulator state');
  endif
  fields = fieldnames(new_state([0;1],1));
  if !isequal(sort(fieldnames(s)),sort(fields)) || ...
      !ischar(s.schema) || !strcmp(s.schema,'gxtxt.adaptive_window_accumulator.v1')
    fail('Unexpected accumulator schema');
  endif
  s.edges = check_edges(s.edges);
  n = numel(s.edges)-1;
  c = scalar_integer(s.channels,'Channel count');
  r = scalar_integer(s.row_count,'Row count');
  if c < 1 || c > 64 || n*c > 500000 || r < 1
    fail('Invalid accumulator dimensions or row count');
  endif
  s.channels = c; s.row_count = r;
  s.source_start = finite_real(s.source_start,'Source start');
  s.source_end = finite_real(s.source_end,'Source end');
  if !isscalar(s.source_start) || !isscalar(s.source_end) || s.source_end < s.source_start || ...
      (r > 1 && s.source_end <= s.source_start)
    fail('Invalid captured source interval');
  endif
  s.previous = finite_real(s.previous,'Previous samples');
  if numel(s.previous) != c || !isvector(s.previous)
    fail('Invalid previous-sample shape');
  endif
  s.previous = reshape(s.previous,1,c);
  for key = {'coverage','segment_count','source_row_first','source_row_last'}
    k=key{1}; a=finite_real(s.(k),k);
    if numel(a) != n || !isvector(a)
      fail(['Invalid accumulator field shape: ' k]);
    endif
    s.(k)=a(:);
  endfor
  for key = {'minimum','maximum','integral','square_integral'}
    k=key{1}; a=finite_real(s.(k),k);
    if !isequal(size(a),[n,c])
      fail(['Invalid accumulator field shape: ' k]);
    endif
    s.(k)=a;
  endfor
  used=s.segment_count>0;
  if any(s.segment_count<0) || any(s.segment_count!=fix(s.segment_count)) || ...
      any(s.coverage<0) || any(s.coverage>diff(s.edges)+coverage_tolerance(s.edges)) || ...
      any((s.coverage>0)!=used) || any(s.square_integral(:)<0) || ...
      any(s.minimum(used,:)(:) > s.maximum(used,:)(:)) || ...
      any(s.source_row_first!=fix(s.source_row_first)) || any(s.source_row_last!=fix(s.source_row_last)) || ...
      any(s.source_row_first(used)<0) || any(s.source_row_last(used)>=r) || ...
      any(s.source_row_last(used)-s.source_row_first(used)!=s.segment_count(used)) || ...
      any(s.source_row_first(!used)!=-1) || any(s.source_row_last(!used)!=-1) || ...
      any(s.integral(!used,:)(:)!=0) || any(s.square_integral(!used,:)(:)!=0)
    fail('Inconsistent accumulator coverage or source row brackets');
  endif
endfunction

function s = accumulate(edges, state, t, y, offset)
  edges=check_edges(edges);
  offset=scalar_integer(offset,'Absolute row offset');
  t=finite_real(t,'Coordinate'); y=finite_real(y,'Samples');
  if !isvector(t) || ndims(y)>2
    fail('Expected coordinate vector and sample matrix');
  endif
  t=t(:); rows_in=numel(t);
  if rows_in>1 && isvector(y) && numel(y)==rows_in
    y=y(:);
  endif
  c=columns(y); n=numel(edges)-1;
  if rows(y)!=rows_in || c<1 || c>64 || n*c>500000 || ...
      rows_in*(c+1)>4194304 || offset+rows_in>=flintmax
    fail('Inconsistent sample dimensions or bounded input budget exceeded');
  endif
  if any(diff(t)<=0) || any(!isfinite(diff(t)))
    fail('Coordinates must be strictly increasing within a run');
  endif
  if isempty(state) && !isstruct(state)
    if offset!=0
      fail('The first chunk must start at source row zero');
    endif
    s=new_state(edges,c);
    s.source_start=t(1);
    base=0;
  else
    s=check_state(state);
    if !isequal(s.edges,edges) || s.channels!=c || s.row_count!=offset
      fail('Chunk identity, dimensions or absolute row offset changed');
    endif
    if t(1)<=s.source_end || !isfinite(t(1)-s.source_end)
      fail('Coordinates must increase across chunk boundaries');
    endif
    t=[s.source_end;t]; y=[s.previous;y]; base=offset-1;
  endif
  s.row_count=offset+rows_in;
  s.source_end=t(end);
  s.previous=y(end,:);
  if numel(t)<2
    return;
  endif

  % lookup is the standard Octave monotone table search. Only windows
  % intersecting this chunk are visited. The carried sample adds exactly
  % one segment at a chunk boundary, with no overlapping segment replay.
  first=max(1,lookup(edges,t(1)));
  last=min(n,lookup(edges,t(end)));
  for k=first:last
    lo=max(edges(k),t(1)); hi=min(edges(k+1),t(end));
    if hi<=lo
      continue;
    endif
    l=lookup(t,lo); r=lookup(t,hi);
    if t(r)<hi
      r+=1;
    endif
    if l<1 || r>numel(t) || r<=l
      fail('Inconsistent interpolation bracket');
    endif
    tt=t(l:r); yy=y(l:r,:);
    % Both clipped endpoints must come from the original segment, even
    % when the complete window lies inside a single interpolation segment.
    a=yy(1,:); b=yy(end,:);
    if tt(1)!=lo
      a=interp1(tt(1:2),yy(1:2,:),lo,'linear');
    endif
    if tt(end)!=hi
      b=interp1(tt(end-1:end),yy(end-1:end,:),hi,'linear');
    endif
    yy(1,:)=reshape(a,1,c); yy(end,:)=reshape(b,1,c);
    tt(1)=lo; tt(end)=hi;
    h=diff(tt);
    u=yy(1:end-1,:); v=yy(2:end,:);
    % Existing trapezoidal integration is exact for the linear interpolant.
    % Its square is quadratic, not linear: integrate each segment exactly.
    integ=trapz(tt,yy,1);
    sqinteg=sum(h.*((u.^2+u.*v+v.^2)./3),1);
    mn=min(yy,[],1); mx=max(yy,[],1);
    if s.segment_count(k)==0
      s.minimum(k,:)=mn; s.maximum(k,:)=mx;
      s.source_row_first(k)=base+l-1;
    else
      if s.source_row_last(k)!=base+l-1
        fail('Noncontiguous window source brackets');
      endif
      s.minimum(k,:)=min(s.minimum(k,:),mn);
      s.maximum(k,:)=max(s.maximum(k,:),mx);
    endif
    s.source_row_last(k)=base+r-1;
    s.segment_count(k)+=r-l;
    s.coverage(k)+=hi-lo;
    s.integral(k,:)+=integ;
    s.square_integral(k,:)+=sqinteg;
  endfor
  s=check_state(s);
endfunction

function out = finalize(state)
  s=check_state(state);
  w=diff(s.edges);
  if s.row_count<2 || s.source_start>s.edges(1) || s.source_end<s.edges(end) || ...
      any(s.segment_count<=0) || any(abs(s.coverage-w)>coverage_tolerance(s.edges))
    fail('Requested windows are not fully covered by the original waveform');
  endif
  pp=s.maximum-s.minimum; avg=s.integral./w;
  ms=s.square_integral./w; rms=sqrt(ms);
  if any(!isfinite([pp(:);avg(:);ms(:);rms(:)]))
    fail('Window results are not representable as finite binary64');
  endif
  out=struct('schema','gxtxt.adaptive_window_statistics.v1', ...
    'window_start',s.edges(1:end-1),'window_end',s.edges(2:end), ...
    'duration',w,'coverage',s.coverage,'minimum',s.minimum,'maximum',s.maximum, ...
    'peak_to_peak',pp,'mean',avg,'rms',rms,'integral',s.integral, ...
    'square_integral',s.square_integral,'mean_square',ms, ...
    'source_row_first',s.source_row_first,'source_row_last',s.source_row_last, ...
    'segment_count',s.segment_count,'source_rows',s.row_count,'channels',s.channels, ...
    'source_start',s.source_start,'source_end',s.source_end, ...
    'method','exact_piecewise_linear_signal_and_square');
endfunction
