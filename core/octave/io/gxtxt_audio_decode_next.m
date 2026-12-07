% SPDX-License-Identifier: GPL-3.0-or-later
function [A,C]=gxtxt_audio_decode_next(A)
  if(A.closed),error('GXTXT:AudioDecode','Decode handle is closed');endif
  fputs(A.bridge_in,"NEXT\n");fflush(A.bridge_in);
  p=gxtxt_table_stream_v3_parts(gxtxt_persistent_bridge_readline(A.bridge_out,A.bridge_pid,'Audio Decode'));
  if(strcmp(p{1},'ERROR')),error('GXTXT:AudioDecode','%s',gxtxt_table_stream_v3_decode(p{2}));endif
  if(numel(p)!=5 || !strcmp(p{1},'CHUNK'))
    error('GXTXT:AudioDecode','Invalid decode chunk record');
  endif
  n=str2double(p{2});ch=str2double(p{3});last=str2double(p{4});
  if(!isfinite(n) || n<0 || n!=fix(n) || !isfinite(ch) || ch<1 || ...
     ch!=fix(ch) || ch!=A.channels || !ismember(last,[0 1]))
    error('GXTXT:AudioDecode','Invalid decode chunk counts or EOF flag');
  endif
  switch(A.sample_format)
    case 'float32', datatype='single';width=4;
    case 'int16', datatype='int16';width=2;
    case 'int32', datatype='int32';width=4;
    otherwise, error('GXTXT:AudioDecode','Unsupported decode sample format');
  endswitch
  if(n==0)
    % A full final chunk may be followed by a normal empty EOF record. Octave's
    % Base64 decoder refuses an empty string; no encoded samples exist here.
    if(last!=1 || !isempty(p{5}))
      error('GXTXT:AudioDecode','An empty decode chunk must be an empty EOF record');
    endif
    v=zeros(0,ch,datatype);
  else
    bytes=uint8(matlab.net.base64decode(p{5}));
    expected=n*ch*width;
    if(!isfinite(expected) || expected>flintmax() || numel(bytes)!=expected)
      error('GXTXT:AudioDecode','Decode payload byte count differs from its frame shape');
    endif
    v=reshape(typecast(bytes,datatype),ch,n)';
  endif
  eof=logical(last);
  C=struct('frames',n,'channels',ch,'values',v,'eof',eof,'interleaved_transport',true);
  A.eof=eof;
endfunction
