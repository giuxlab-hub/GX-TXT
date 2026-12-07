function snapshot=gxtxt_api_registration(api_id,operation)
% Inspect an actually loaded operation entry; grant no invocation rights.
% SPDX-License-Identifier: GPL-3.0-or-later
  request=struct('action','registration','api_id',api_id,'operation',operation);
  snapshot=gxtxt_script_bridge_internal('request',request);
endfunction
