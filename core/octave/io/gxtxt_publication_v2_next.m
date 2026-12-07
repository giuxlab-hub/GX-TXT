function P = gxtxt_publication_v2_next(P, dataset_id, contract, notes, report_output)
  % SPDX-License-Identifier: GPL-3.0-or-later
  % Stage a related Dataset under the same producer, sources and ownership policy.
  if (nargin < 5), report_output = ''; endif
  fields = {'NEXT', gxtxt_publication_v2_encode(dataset_id), ...
            gxtxt_publication_v2_encode(contract), gxtxt_publication_v2_encode(notes), ...
            gxtxt_publication_v2_encode(report_output)};
  [P, reply] = gxtxt_publication_v2_call(P, strjoin(fields, sprintf('\t')));
  P.provider = gxtxt_table_stream_v3_decode(reply{2});
  P.resource_scope = gxtxt_table_stream_v3_decode(reply{3});
  P.report_stage = gxtxt_table_stream_v3_decode(reply{4});
  P.grouped = true;
endfunction
