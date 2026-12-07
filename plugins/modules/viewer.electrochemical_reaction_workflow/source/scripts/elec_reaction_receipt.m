function elec_reaction_receipt(path,record)
% Write only a Job-owned output file; no Session registry mutation.
  fid=fopen(path,'w');
  if fid<0,error('Reaction:Receipt','Cannot write owned execution receipt');endif
  unwind_protect
    fprintf(fid,'%s\n',jsonencode(record));
  unwind_protect_cleanup
    fclose(fid);
  end_unwind_protect
endfunction
