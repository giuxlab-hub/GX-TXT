% SPDX-License-Identifier: GPL-3.0-or-later
% Minimal SI-prefix/unit parser for GX-TXT Unit/Dimension API v1.
% v0.9.7.1 also recognizes identity-preserved semantic level units
% dB, dBFS and FS; v0.9.7.3 adds ppm and pH as identity-only metadata.
% Returns scale to canonical symbolic SI dimensions and a dimension key.
function U = gxtxt_unit_parse(unit)
  unit=strtrim(unit);
  unit=strrep(strrep(unit,'µ','u'),'μ','u');
  unit=strrep(unit,'Ω','Ohm');unit=strrep(unit,'·','*');
  metre='(^|[*/])((?:da|[QRYZEPTGMkhdcmunpfazyrq])?m)';
  unit=regexprep(unit,[metre '(?:2|²)(?=$|[*/])'],'$1$2^2');
  unit=regexprep(unit,[metre '(?:3|³)(?=$|[*/])'],'$1$2^3');
  R=gxtxt_unit_registry_lookup(unit);
  if(!isempty(fieldnames(R)) && !isempty(R.canonical_unit))
    U=struct('unit',unit,'scale',1,'dims',struct(),'dimensionless',false,'kind','registered','semantic',unit);return;
  endif
  % Registry lookup stays live above. Only bounded built-in linear parses are cached.
  persistent keys={} parsed={} next_slot=1;
  eligible=ischar(unit)&&isrow(unit)&&numel(unit)<=512;
  if(eligible)
    index=find(strcmp(keys,unit),1);
    if(!isempty(index)),U=parsed{index};return;endif
  endif
  U=parse_text_unit(unit);
  if(eligible&&strcmp(U.kind,'linear'))
    keys{next_slot}=unit;
    parsed{next_slot}=U;
    next_slot=mod(next_slot,64)+1;
  endif
endfunction
function U=parse_text_unit(unit)
  sem=semantic_unit_key(unit);
  if(!isempty(sem))
    U=struct('unit',unit,'scale',1,'dims',struct(),'dimensionless',false,'kind','semantic','semantic',sem);return;
  endif
  if(isempty(unit)||any(strcmp(unit,{'1','dimensionless'})))
    U=struct('unit',unit,'scale',1,'dims',struct(),'dimensionless',true,'kind','linear','semantic','');return;
  endif
  parts=regexp(unit,'([*/])','split');ops=regexp(unit,'([*/])','tokens');
  dims=struct();scale=1;sign=1;
  for i=1:numel(parts)
    tok=strtrim(parts{i});if(isempty(tok)),error('GXTXT:Unit','invalid unit expression: %s',unit);endif
    if(i>1),op=ops{i-1}{1};if(strcmp(op,'/')),sign=-1;else sign=1;endif;else sign=1;endif
    % Captured rate units use literal reciprocal forms such as 1/s. Preserve
    % their identity while treating the exact token 1 as a neutral factor.
    if(strcmp(tok,'1')),continue;endif
    m=regexp(tok,'^([A-Za-z]+)(?:\^([+-]?[0-9]+))?$','tokens','once');if(isempty(m)),error('GXTXT:Unit','unsupported unit token: %s',tok);endif
    sym=m{1};pw=1;if(numel(m)>1&&!isempty(m{2})),pw=str2double(m{2});endif;pw*=sign;
    try [sc,bd]=single_unit(sym);
    catch
      U=struct('unit',unit,'scale',1,'dims',struct(),'dimensionless',false,'kind','opaque','semantic',unit);return;
    end_try_catch
    scale*=sc^pw;dims=merge_dims(dims,bd,pw);
  endfor
  U=struct('unit',unit,'scale',scale,'dims',dims,'dimensionless',isempty(fieldnames(dims)),'kind','linear','semantic','');
endfunction
function sem=semantic_unit_key(u)
  if(any(strcmp(u,{'dB','dBFS','FS','ppm','pH'}))),sem=u;else sem='';endif
endfunction
function [sc,d]=single_unit(sym)
  % Time aliases take precedence over prefix splitting.
  if(strcmp(sym,'min')),sc=60;d=base_dims('s');return;endif
  if(strcmp(sym,'h')),sc=3600;d=base_dims('s');return;endif
  if(strcmp(sym,'day')),sc=86400;d=base_dims('s');return;endif

  persistent prefixes={'Q','R','Y','Z','E','P','T','G','M','k','h','da','d','c','m','u','n','p','f','a','z','y','r','q'};
  persistent exponents=[30 27 24 21 18 15 12 9 6 3 2 1 -1 -2 -3 -6 -9 -12 -15 -18 -21 -24 -27 -30];
  persistent bases={'A','V','s','Hz','Ohm','F','H','W','J','K','mol','m','g','N','Pa','C','S','Wb','T','L','l'};
  base=sym;
  exponent=0;
  if(!any(strcmp(sym,bases)))
    base='';
    for i=1:numel(prefixes)
      prefix=prefixes{i};
      if(length(sym)<=length(prefix)||!strncmp(sym,prefix,length(prefix))),continue;endif
      candidate=sym(length(prefix)+1:end);
      if(any(strcmp(candidate,bases)))
        base=candidate;
        exponent=exponents(i);
        break;
      endif
    endfor
    if(isempty(base)),error('GXTXT:Unit','unknown unit: %s',sym);endif
  endif
  if(any(strcmp(base,{'L','l'})))
    % The litre is exactly one cubic decimetre, including in compound units.
    exponent-=3;
  elseif(any(strcmp(base,{'N','Pa'})))
    % Mechanical dimensions use grams as the mass basis.
    exponent+=3;
  endif
  sc=10^exponent;
  d=base_dims(base);
endfunction
function d=base_dims(b)
  switch b
    case 'A', d=struct('A',1);
    case 'V', d=struct('V',1);
    case 's', d=struct('s',1);
    case 'Hz', d=struct('s',-1);
    case 'Ohm', d=struct('V',1,'A',-1);
    case 'F', d=struct('A',1,'s',1,'V',-1);
    case 'H', d=struct('V',1,'s',1,'A',-1);
    case 'W', d=struct('V',1,'A',1);
    case 'J', d=struct('V',1,'A',1,'s',1);
    case 'K', d=struct('K',1);
    case 'mol', d=struct('mol',1);
    case 'm', d=struct('m',1);
    case 'g', d=struct('g',1);
    case 'N', d=struct('g',1,'m',1,'s',-2);
    case 'Pa', d=struct('g',1,'m',-1,'s',-2);
    case 'C', d=struct('A',1,'s',1);
    case 'S', d=struct('A',1,'V',-1);
    case 'Wb', d=struct('V',1,'s',1);
    case 'T', d=struct('V',1,'s',1,'m',-2);
    case {'L','l'}, d=struct('m',3);
  endswitch
endfunction
function d=merge_dims(d,a,mul)
  f=fieldnames(a);for i=1:numel(f),k=f{i};if(!isfield(d,k)),d.(k)=0;endif;d.(k)+=a.(k)*mul;if(d.(k)==0),d=rmfield(d,k);endif;endfor
endfunction
