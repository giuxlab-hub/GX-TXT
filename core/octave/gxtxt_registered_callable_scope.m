function gxtxt_registered_callable_scope(state)
% CORE source scope: only a validated identifier enters the parser expression.
% Compile before source can shadow eval; capture before it can overwrite state.
% A single cell argument avoids colliding with a function named varargin.
  state.run = eval(['@(' state.argument ') ' state.entrypoint '(' state.argument '{:})']);
  state.capture(struct('run', state.run, 'where', @() state.inspector(state.entrypoint)));
  state = rmfield(state, 'capture');
  source(state.snapshot);
endfunction
