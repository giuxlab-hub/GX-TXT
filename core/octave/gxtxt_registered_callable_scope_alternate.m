function gxtxt_registered_callable_scope_alternate(alternate_state)
% Alternate isolated scope for a callable named state or the primary scope.
% Keep this in its own file: Octave statically binds same-file function names.
  alternate_state.run = eval(['@(' alternate_state.argument ') ' alternate_state.entrypoint '(' alternate_state.argument '{:})']);
  alternate_state.capture(struct('run', alternate_state.run, 'where', @() alternate_state.inspector(alternate_state.entrypoint)));
  alternate_state = rmfield(alternate_state, 'capture');
  source(alternate_state.snapshot);
endfunction
