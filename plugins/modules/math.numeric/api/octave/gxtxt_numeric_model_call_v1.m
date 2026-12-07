% Declarative, data-only model callbacks for guided NUMERIC_API_v1 clients.
% SPDX-License-Identifier: GPL-3.0-or-later
function out = gxtxt_numeric_model_call_v1(operation, mode, operands, model, unused, options)
  if(!strcmp(mode,'model') || !iscell(operands) || !isstruct(model) || !isfield(model,'kind') || !isstruct(options))
    error('GXTXT:Numeric:InvalidArguments','model call requires a declared model, typed operands and options');
  endif
  if(strncmp(operation,'foundation.',11))
    parts=strsplit(operation,'.');
    if(numel(parts)!=3 || numel(operands)!=2),error('GXTXT:Numeric:InvalidArguments','foundation model call requires family, action and two data operands');endif
    family=parts{2};action=parts{3};
    switch(family)
      case 'calculus',callback=@(x) model_value(model,x);
      case 'equations'
        if(strcmp(action,'continuation')),callback=@(x,p) model_value(model,x,p);
        else callback=@(x) model_value(model,x);endif
      case 'ode',callback=@(t,y) model_ode(model,t,y);
      case 'constrained',callback=@(x) model_value(model,x);
      case 'variational'
        if(strcmp(action,'legendre'))
          if(strcmp(model.kind,'quadratic_lagrangian'))
            [mass,stiffness,q,v]=quadratic_components(model,operands{1},operands{2});
            if(isreal(mass) && isreal(stiffness) && isreal(q) && isreal(v))
              out=quadratic_legendre(mass,stiffness,q,v);
              return;
            endif
          endif
          % Complex callbacks retain the foundation's original dot-product convention.
          callback=@(q,v) model_lagrangian(model,0,q,v);
        elseif(any(strcmp(action,{'action','functional','euler_lagrange_residual'})))
          callback=@(t,q,v) model_lagrangian(model,t,q,v);
        else
          callback=@(t,q) model_value(model,q);
        endif
      otherwise,error('GXTXT:Numeric:UnknownOperation','no declarative callback for foundation family');
    endswitch
    out=gxtxt_numeric_v1('foundation',family,action,callback,operands{1},operands{2},options);
  else
    switch(operation)
      case 'nonlinear_fit'
        if(numel(operands)!=3),error('GXTXT:Numeric:InvalidArguments','nonlinear fit needs X, Y and initial parameters');endif
        callback=@(p,x) model_fit(model,x,p);
        if(strcmp(model.kind,'expression')||!isfield(options,'solver')||any(strcmp(options.solver,{'auto','ceres'}))),callback=model;endif
        out=gxtxt_numeric_v1(operation,callback,operands{1},operands{2},operands{3},options);
      case 'dataset_nonlinear_fit'
        if(numel(operands)!=5),error('GXTXT:Numeric:InvalidArguments','Dataset nonlinear fit needs Session, Dataset ID, X/Y variable IDs and initial parameters');endif
        callback=@(p,x) model_fit(model,x,p);
        if(strcmp(model.kind,'expression')||!isfield(options,'solver')||any(strcmp(options.solver,{'auto','ceres'}))),callback=model;endif
        out=gxtxt_numeric_v1(operation,operands{1},operands{2},operands{3},operands{4},callback,operands{5},options);
      case {'root_find','minimize_1d','minimize'}
        if(numel(operands)!=1),error('GXTXT:Numeric:InvalidArguments','root/minimize model call needs one data operand');endif
        callback=@(x) model_value(model,x);
        out=gxtxt_numeric_v1(operation,callback,operands{1},options);
      otherwise,error('GXTXT:Numeric:UnknownOperation','no declarative model binding for operation');
    endswitch
  endif
  if(!isstruct(out)),out=struct('value',out);endif
endfunction

function value=model_value(model,x,parameter)
  if(nargin<3),parameter=1;endif
  switch(model.kind)
    case 'polynomial'
      if(!isfield(model,'coefficients')),error('GXTXT:Numeric:InvalidModel','polynomial model requires coefficients');endif
      value=polyval(model.coefficients(:).',x);
    case 'quadratic_norm'
      center=zeros(size(x));if(isfield(model,'center')),center=model.center;endif
      if(numel(center)!=numel(x)),error('GXTXT:Numeric:DimensionMismatch','quadratic center and point must match');endif
      value=sum((x(:)-center(:)).^2);
    case 'linear_system'
      if(!isfield(model,'matrix') || !isfield(model,'target')),error('GXTXT:Numeric:InvalidModel','linear system requires matrix and target');endif
      value=model.matrix*x(:)-parameter*model.target(:);
    otherwise,error('GXTXT:Numeric:InvalidModel','unsupported scalar/vector model kind');
  endswitch
endfunction

function value=model_fit(model,x,p)
  p=p(:);x=x(:);
  switch(model.kind)
    case 'linear',value=p(1)+p(2)*x;
    case 'polynomial_fit',value=polyval(p(:).',x);
    case 'exponential'
      if(numel(p)!=3),error('GXTXT:Numeric:DimensionMismatch','exponential model needs amplitude, rate and offset');endif
      value=p(1)*exp(p(2)*x)+p(3);
    case 'gaussian'
      if(numel(p)!=4 || p(3)==0),error('GXTXT:Numeric:DimensionMismatch','Gaussian model needs amplitude, center, nonzero width and offset');endif
      value=p(1)*exp(-0.5*((x-p(2))/p(3)).^2)+p(4);
    otherwise,error('GXTXT:Numeric:InvalidModel','unsupported fitting model kind');
  endswitch
endfunction

function value=model_ode(model,t,y)
  if(!strcmp(model.kind,'linear_ode') || !isfield(model,'matrix'))
    error('GXTXT:Numeric:InvalidModel','linear ODE model requires a matrix');
  endif
  offset=zeros(numel(y),1);if(isfield(model,'offset')),offset=model.offset(:);endif
  value=model.matrix*y(:)+offset;
endfunction

function value=model_lagrangian(model,t,q,v)
  if(!strcmp(model.kind,'quadratic_lagrangian'))
    error('GXTXT:Numeric:InvalidModel','variational action requires a quadratic Lagrangian model');
  endif
  [mass,stiffness,q,v]=quadratic_components(model,q,v);
  value=0.5*sum(mass.*v.^2)-0.5*sum(stiffness.*q.^2);
endfunction

function [mass,stiffness,q,v]=quadratic_components(model,q,v)
  if(!isfield(model,'mass') || !isfield(model,'stiffness'))
    error('GXTXT:Numeric:InvalidModel','quadratic Lagrangian needs mass and stiffness vectors');
  endif
  mass=model.mass(:);stiffness=model.stiffness(:);q=q(:);v=v(:);
  if(numel(mass)!=numel(q) || numel(stiffness)!=numel(q) || numel(v)!=numel(q))
    error('GXTXT:Numeric:DimensionMismatch','Lagrangian parameters and coordinates must match');
  endif
endfunction


function out=quadratic_legendre(mass,stiffness,q,v)
  inputs={mass,stiffness,q,v};
  if(any(cellfun(@(x) !isnumeric(x) || isempty(x) || any(!isfinite(x)),inputs)))
    error('GXTXT:Numeric:InvalidOperand','quadratic Legendre coordinates and parameters must be finite numeric data');
  endif
  mass=double(mass);stiffness=double(stiffness);q=double(q);v=double(v);
  momentum=mass.*v;
  if(any(!isfinite(momentum)) || any(momentum==0 & mass!=0 & v!=0))
    error('GXTXT:Numeric:Range','quadratic Legendre momentum exceeds the finite nonzero binary64 range');
  endif
  hamiltonian=quadratic_energy([mass;stiffness],[v;q]);
  out=struct('momentum',momentum,'hamiltonian',hamiltonian);
endfunction

function energy=quadratic_energy(coefficients,coordinates)
  % H = sum(c*x^2/2). Each finite binary64 operand has an integer significand
  % of at most 53 bits. Accumulate the signed products before rounding, so a
  % large potential, or even an individually overflowing term, cannot erase a
  % representable remainder belonging to another coordinate.
  active=(coefficients!=0 & coordinates!=0);
  if(!any(active)),energy=0;return;endif
  c=coefficients(active);x=coordinates(active);
  [fc,ec]=log2(abs(c));[fx,ex]=log2(abs(x));
  exponents=ec+2*ex-3*53-1;
  width=10;base=2^width;
  origin=width*floor(min(exponents)/width);
  offsets=exponents-origin;
  starts=1+floor(offsets/width);
  shifts=mod(offsets,width);
  % Six base-1024 digits hold each significand. A triple convolution has
  % sixteen digits before carries. Reserve headroom for summing every row.
  bins=zeros(1,max(starts)+18+ceil(log2(numel(c))/width));
  places=53-(0:5)*width;
  for i=1:numel(c)
    cd=mod(floor(pow2(fc(i),places)),base);
    xd=mod(floor(pow2(fx(i),places)),base);
    product=conv(cd,conv(xd,xd));
    range=starts(i)+(0:numel(product)-1);
    bins(range)+=sign(c(i))*2^shifts(i)*product;
    % At most 27 triple-digit products contribute to any coefficient.
    % Including its alignment shift, 256 such rows still fit exactly in 53 bits.
    if(mod(i,256)==0),bins=quadratic_carry(bins,base);endif
  endfor
  bins=quadratic_carry(bins,base);
  direction=1;
  if(bins(end)<0)
    direction=-1;
    bins=quadratic_carry(-bins,base);
  endif
  last=find(bins!=0,1,'last');
  if(isempty(last)),energy=0;return;endif
  % All represented bits fit in a few kilobytes even at the binary64 range
  % limits. Round to nearest, ties to even, including the subnormal interval.
  bits=reshape(dec2bin(bins(last:-1:1),width).',1,[]);
  bits=bits(find(bits=='1',1):end);
  discarded=max([0,numel(bits)-53,-1074-origin]);
  kept=numel(bits)-discarded;
  if(kept<0)
    error('GXTXT:Numeric:Range','nonzero quadratic Hamiltonian underflows binary64');
  endif
  significand=0;
  if(kept>0),significand=bin2dec(bits(1:kept));endif
  if(discarded>0 && bits(kept+1)=='1' && (any(bits(kept+2:end)=='1') || mod(significand,2)==1))
    significand+=1;
  endif
  energy=direction*pow2(significand,origin+discarded);
  if(!isfinite(energy) || energy==0)
    error('GXTXT:Numeric:Range','nonzero quadratic Hamiltonian exceeds the finite nonzero binary64 range');
  endif
endfunction

function digits=quadratic_carry(digits,base)
  for j=1:numel(digits)-1
    carry=floor(digits(j)/base);
    digits(j)-=carry*base;
    digits(j+1)+=carry;
  endfor
endfunction
