% Ordered direct-model parameter metadata; no fitting or parameter edits.
% SPDX-License-Identifier: GPL-3.0-or-later
function out=gxtxt_numeric_curve_parameter_metadata_v1(model)
  if(!isstruct(model)||numel(model)!=1||!isfield(model,'model')||!ischar(model.model))
    error('GXTXT:Numeric','A declared direct curve model is required');
  endif
  kind=model.model;ids={};labels={};roles={};
  out=struct('schema','gxtxt.curve_parameter_metadata.v1','model',kind);
  if(strcmp(kind,'fourier'))
    order=model.order;
    if(!isscalar(order)||!isfinite(order)||order<1||order!=fix(order)||numel(model.coefficients)!=2*order+1)
      error('GXTXT:Numeric','Fourier coefficient count differs from its harmonic order');
    endif
    % The existing fit supports orders beyond the bounded manual editor. This
    % metadata projection is bounded by its already-returned coefficient count.
    ids={'constant'};labels={'C0'};
    for k=1:order
      ids{end+1}=sprintf('cos_%d',k);ids{end+1}=sprintf('sin_%d',k);
      labels{end+1}=sprintf('Ccos_%d',k);labels{end+1}=sprintf('Csin_%d',k);
    endfor
    roles=repmat({'response'},1,numel(ids));out.order=order;
  elseif(any(strcmp(kind,{'quadratic_bezier','cubic_bezier'})))
    degree=2;if(strcmp(kind,'cubic_bezier')),degree=3;endif
    if(!isequal(size(model.control_points),[degree+1,2]))
      error('GXTXT:Numeric','Control-point shape differs from the declared Bezier degree');
    endif
    % Reuse the original column-major X-then-Y control identity convention.
    for axis={'x','y'}
      for k=0:degree
        ids{end+1}=sprintf('%s_control_%d',axis{1},k);
        labels{end+1}=sprintf('P%d%s',k,axis{1});
        roles{end+1}=[axis{1},'_coordinate'];
      endfor
    endfor
    out.degree=degree;
  else
    error('GXTXT:Numeric','This curve has no declared finite parameter metadata');
  endif
  out.parameter_ids=ids;out.parameter_labels=labels;out.unit_roles=roles;
endfunction
