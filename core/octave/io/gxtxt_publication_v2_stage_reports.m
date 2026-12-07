function P = gxtxt_publication_v2_stage_reports(P, output_dir)
  % Commit all module-declared reports in the Dataset publication transaction.
  % SPDX-License-Identifier: GPL-3.0-or-later
  fields = {'REPORT_STAGE', gxtxt_publication_v2_encode(output_dir)};
  [P, reply] = gxtxt_publication_v2_call(P, strjoin(fields, sprintf('\t')));
  if (numel(reply) != 2 || !strcmp(reply{1}, 'REPORT_STAGE'))
    error('GXTXT:Publication', 'Invalid report staging reply');
  endif
  P.report_stage = gxtxt_table_stream_v3_decode(reply{2});
  P.grouped = true;
endfunction
