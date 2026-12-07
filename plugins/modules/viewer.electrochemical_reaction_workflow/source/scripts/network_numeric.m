function out=network_numeric(varargin)
% Use the existing CORE-owned public Numeric resolver on the managed path.
% Project source paths and provider binding identity remain their owners.
  if exist('gxtxt_analysis_numeric_call','file')!=2
    error('Network:Numeric','The managed Script runtime must expose its existing CORE Numeric helper');
  endif
  out=gxtxt_analysis_numeric_call(varargin{:});
endfunction
