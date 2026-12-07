function keep=pd_3d_row_mask(info,ch)
% Reuse the Graph Series predicates before reduction or rectangular grid checks.
% SPDX-License-Identifier: GPL-3.0-only
  keep=gxtxt_graph_series_filter_mask(ch,info.row_filters);
  if(!isempty(info.source_row_ordinals))
    rows=ch.offset+(0:ch.nrows-1)';
    keep&=ismember(rows,info.source_row_ordinals);
  endif
endfunction
