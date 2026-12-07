% Optional exact typed source-coordinate pass-through for Dataset Expression.
% SPDX-License-Identifier: GPL-3.0-or-later
function coordinate=gxtxt_expression_coordinate_v1(cfg,lookup,source_rows,output_vid)
  if(!isnumeric(source_rows)||!isvector(source_rows)||numel(source_rows)<2|| ...
     any(!isfinite(source_rows))||any(source_rows<1)||any(source_rows!=fix(source_rows))||any(diff(source_rows)<=0))
    error('analysis.dataset_expression: coordinate requires ordered genuine multirow source indices');
  endif
  source_rows=source_rows(:);
  [~,~,meta]=gxtxt_analysis_source_variable_meta(cfg,'primary',lookup);
  source_id=strtrim(gxtxt_ini_get(cfg,'analysis_source.primary.dataset_id',''));
  if(!isstruct(meta)||!isfield(meta,'found')||!meta.found||isempty(meta.variable_id)||!strcmp(meta.dataset_id,source_id))
    error('analysis.dataset_expression: retained coordinate stable source binding is unavailable');
  endif
  stream=gxtxt_table_stream_open_source(cfg,'primary',{meta.variable_id},65536, ...
    struct('start',0,'count',-1,'require_direct',false,'numeric_transport','auto'));
  unwind_protect
    if(!isfield(stream,'api_version')||stream.api_version<3||numel(stream.schema)!=1)
      error('analysis.dataset_expression: coordinate requires typed Table Stream v3 schema');
    endif
    s=stream.schema(1);id=s.variable_id;
    if(isempty(id)||strcmp(id,'source_row')||strcmp(id,output_vid))
      error('analysis.dataset_expression: retained coordinate ID conflicts with output identities');
    endif
    if(!strcmp(s.value_kind,'number'))
      error('analysis.dataset_expression: coordinate requires ordinary numeric source semantics; formatted/elapsed time needs a separately reviewed normalization contract');
    endif
    dtypes={'float64','float32','int8','int16','int32','int64','uint8','uint16','uint32','uint64'};
    classes={'double','single','int8','int16','int32','int64','uint8','uint16','uint32','uint64'};
    dtype=find(strcmp(dtypes,s.dtype),1);
    if(isempty(dtype)),error('analysis.dataset_expression: unsupported retained-coordinate dtype');endif
    label=s.display_label;if(isempty(label)),label=s.canonical;endif
    schema=struct('dtype',s.dtype,'dimension_ids','row','name',label,'unit',s.unit, ...
      'semantic_role',s.semantic_role,'coordinate_role','coordinate','axis_kind','explicit');
    blocks={};copied=0;
    while(!stream.eof)
      [stream,chunk]=gxtxt_table_stream_next(stream);
      if(chunk.nrows<1),continue;endif
      column=chunk.values{1};
      if(!strcmp(class(column),classes{dtype})||!isreal(column)||numel(column)!=chunk.nrows)
        error('analysis.dataset_expression: coordinate transport changed its declared numeric dtype/shape');
      endif
      positions=find(source_rows>=chunk.first_row & source_rows<=chunk.last_row);
      if(isempty(positions)),continue;endif
      if(!isequal(positions(:),(copied+1:copied+numel(positions))'))
        error('analysis.dataset_expression: coordinate stream/source-row mapping is inconsistent');
      endif
      local=source_rows(positions)-chunk.first_row+1;
      if(isfield(chunk,'missing_masks')&&!isempty(chunk.missing_masks{1})&&any(chunk.missing_masks{1}(local)))
        error('analysis.dataset_expression: source coordinate has missing values without an exact numeric representation');
      endif
      blocks{end+1}=column(local)(:);copied+=numel(positions);
    endwhile
    if(copied!=numel(source_rows)),error('analysis.dataset_expression: coordinate source rows are unavailable');endif
    coordinate=struct('variable_id',id,'schema',schema,'values',vertcat(blocks{:}));
  unwind_protect_cleanup
    stream=gxtxt_table_stream_close(stream);
  end_unwind_protect
endfunction
