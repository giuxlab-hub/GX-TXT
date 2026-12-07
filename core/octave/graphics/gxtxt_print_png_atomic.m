% SPDX-License-Identifier: GPL-3.0-or-later
% Write a temporary PNG and replace the target only after printing succeeds.
% Copyright (C) 2026 Giuseppe Lanzani / giux-lab.it
function gxtxt_print_png_atomic(fig, target, dpi, raster)
  if (nargin < 3 || !isfinite(dpi) || dpi < 72), dpi = 200; endif
  if(nargin<4),raster=struct();endif
  if(!isstruct(raster)||any(!ismember(fieldnames(raster),{'device','python_command'}))),error('GXTXT:PNGDevice','Invalid raster options');endif
  device='png';if(isfield(raster,'device')),device=raster.device;endif
  if(!any(strcmp(device,{'png','pngcairo'}))),error('GXTXT:PNGDevice','Unsupported PNG device');endif
  python='python3';if(isfield(raster,'python_command')),python=raster.python_command;endif
  line_opacity=gxtxt_plot_has_line_opacity(fig);
  if(line_opacity)
    if(!strcmpi(graphics_toolkit(fig),'gnuplot')),error('GXTXT:LineOpacityToolkit','Partial line opacity requires the existing GNUplot Cairo exporter');endif
    device='pngcairo';
  endif
  [d,n,e] = fileparts(target);
  if (isempty(d)), d = pwd(); endif
  if (exist(d,'dir') != 7), mkdir(d); endif
  if (isempty(e)), e = '.png'; endif
  nonce = sprintf('%08x', randi([0 2^31-1]));
  tmp = fullfile(d, ['.' n '.gxtxt_' nonce e]);
  if(isappdata(fig,'gxtxt_render_settings_context'))
    stage=fullfile(d,['.gxtxt-render-' num2str(getpid()) '-' nonce]);
    if(exist(stage,'file')||exist(stage,'dir')),error('GXTXT:RenderStage','Render staging identity already exists');endif
    mkdir(stage);setappdata(fig,'gxtxt_render_settings_stage',stage);
    tmp=fullfile(stage,[n e]);
  endif
  unwind_protect
    % Framework-owned finalization: apply current per-plot Axes/grid overrides
    % after the plugin has finished drawing and immediately before export.
    % This deliberately does not alter legend configuration or rendering.
    try gxtxt_plot_finalize_output(fig,target);
    catch err
      if(any(strcmp(err.identifier,{'GXTXT:TickFormat','GXTXT:AxisStep'}))),rethrow(err);endif
      warning('GXTXT:PlotFinalize','Plot finalization failed for %s: %s',target,err.message);
    end_try_catch
    % Flush automatic ticks/labels/layout, then synchronize the inner data
    % rectangle once more at the last safe point before GNUplot export.
    try drawnow(); gxtxt_plot_sync_overlay_axes(fig); catch err; warning('GXTXT:OverlaySync','Dual-Y axis sync failed for %s: %s',target,err.message); end_try_catch
    % Reapply after all colorbar, legend and layout changes. The axis stores
    % the resolved public policy; no camera setting is changed here.
    axs=findall(fig,'type','axes');
    for k=1:numel(axs)
      mode='auto';ratio='';
      try mode=getappdata(axs(k),'gxtxt_plot_aspect_mode');catch;end_try_catch
      try ratio=getappdata(axs(k),'gxtxt_plot_aspect_ratio');catch;end_try_catch
      if(gxtxt_plot_axis_is_3d(axs(k)))
        gxtxt_plot_apply_aspect3d(axs(k),mode,ratio);
      elseif(strcmp(mode,'xy_equal'))
        gxtxt_plot_apply_aspect2d(axs(k),mode);
      endif
    endfor
    gxtxt_plot_normalize_zero_ticks(fig);
    background=[1 1 1];
    try background=get(fig,'color');catch;end_try_catch
    toolkit='';try toolkit=graphics_toolkit(fig);catch;end_try_catch
    transparent=ischar(background)&&strcmpi(strtrim(background),'none');
    if(transparent)
      if(!strcmpi(toolkit,'gnuplot')),error('GXTXT:TransparentBackground','Transparent PNG requires the GNUplot pngcairo renderer');endif
      prior_hardcopy=get(fig,'inverthardcopy');
      data_axes=[];prior_colors={};
      for k=1:numel(axs)
        tag='';try tag=lower(get(axs(k),'tag'));catch;end_try_catch
        if(!isempty(strfind(tag,'legend'))||!isempty(strfind(tag,'colorbar'))),continue;endif
        data_axes(end+1)=axs(k);prior_colors{end+1}=get(axs(k),'color');
        set(axs(k),'color','none');
      endfor
      unwind_protect
        set(fig,'inverthardcopy','off');
        % pngcairo uses a fixed raster resolution for paper sizes. Supply the
        % requested pixel dimensions explicitly so transparency preserves the
        % same image-size contract as the normal PNG renderer.
        prior_units=get(fig,'units');
        set(fig,'units','pixels');position=get(fig,'position');
        set(fig,'units',prior_units);
        if(strcmp(device,'pngcairo')),print_raster(fig,tmp,dpi,device,python);
        else gxtxt_plot_print(fig,tmp,'-dpngcairo',sprintf('-S%d,%d',round(position(3)),round(position(4))));endif
      unwind_protect_cleanup
        set(fig,'inverthardcopy',prior_hardcopy);
        for k=1:numel(data_axes),try set(data_axes(k),'color',prior_colors{k});catch;end_try_catch;endfor
      end_unwind_protect
    elseif(line_opacity)
      prior_hardcopy=get(fig,'inverthardcopy');prior_colors={};data_axes=[];
      unwind_protect
        if(isnumeric(background)&&numel(background)==3&&any(abs(background(:)'-[1 1 1])>1e-6))
          % Match the original completed nonwhite PNG canvas, but blend the
          % native alpha against that actual color before pixels are captured.
          % Recoloring an already blended white canvas would falsify alpha.
          set(fig,'inverthardcopy','off');
          for k=1:numel(axs)
            color=get(axs(k),'color');
            owned=isappdata(axs(k),'gxtxt_plot_legend_owner')&&isequal(getappdata(axs(k),'gxtxt_plot_legend_owner'),true);
            if(isnumeric(color)&&!owned)
              data_axes(end+1)=axs(k);prior_colors{end+1}=color;
              set(axs(k),'color',background);
            endif
          endfor
        endif
        print_raster(fig,tmp,dpi,device,python);
      unwind_protect_cleanup
        set(fig,'inverthardcopy',prior_hardcopy);
        for k=1:numel(data_axes),if(ishandle(data_axes(k))),set(data_axes(k),'color',prior_colors{k});endif;endfor
      end_unwind_protect
    elseif(strcmpi(toolkit,'gnuplot')&&isnumeric(background)&&numel(background)==3&&any(abs(background(:)'-[1 1 1])>1e-6))
      raw=fullfile(d,['.' n '.gxtxt_' nonce '.raw.png']);
      unwind_protect
        print_raster(fig,raw,dpi,device,python);
        rgb=round(255*min(1,max(0,background(:)')));
        hex=sprintf('#%02x%02x%02x',rgb(1),rgb(2),rgb(3));
        helper=fullfile(fileparts(mfilename('fullpath')),'gxtxt_png_background.py');
        protected=[];
        for k=1:numel(axs)
          if(isappdata(axs(k),'gxtxt_plot_legend_owner')&&isequal(getappdata(axs(k),'gxtxt_plot_legend_owner'),true)&&isnumeric(get(axs(k),'color')))
            units=get(axs(k),'units');set(axs(k),'units','normalized');
            protected(end+1,:)=get(axs(k),'position');set(axs(k),'units',units);
          endif
        endfor
        command=sprintf('%s %s %s %s %s %s',shell_quote(python),shell_quote(helper),shell_quote(raw),shell_quote(tmp),shell_quote(hex),shell_quote(jsonencode(protected)));
        [status,output]=system(command);
        if(status!=0),error('GXTXT:BackgroundRaster','%s',output);endif
      unwind_protect_cleanup
        if(exist(raw,'file')==2),unlink(raw);endif
      end_unwind_protect
    elseif(strcmpi(toolkit,'qt'))
      % Qt print otherwise replaces the configured figure background with
      % white. Preserve the same explicit color contract as the other CORE
      % renderers, restoring the caller's figure on success or export error.
      prior_hardcopy=get(fig,'inverthardcopy');
      unwind_protect
        set(fig,'inverthardcopy','off');
        gxtxt_plot_print(fig,tmp,'-dpng',sprintf('-r%d',round(dpi)));
      unwind_protect_cleanup
        set(fig,'inverthardcopy',prior_hardcopy);
      end_unwind_protect
    else
      print_raster(fig,tmp,dpi,device,python);
    endif
    if(strcmp(device,'pngcairo'))
      helper=fullfile(fileparts(mfilename('fullpath')),'gxtxt_png_density.py');
      command=sprintf('%s %s %s %d',shell_quote(python),shell_quote(helper),shell_quote(tmp),round(dpi));
      [status,output]=system(command);if(status!=0),error('GXTXT:PNGDensity','%s',output);endif
    endif
    % Calibrate selection geometry against the exported raster itself. GNUplot
    % can change the inner plot rectangle without changing axes.Position.
    try
      metadata_target=target;if(isappdata(fig,'gxtxt_render_settings_context')),metadata_target=tmp;endif
      gxtxt_plot_write_metadata(fig,metadata_target,tmp,device);
    catch err
      [meta_dir,meta_name,~]=fileparts(metadata_target);
      try unlink(fullfile(meta_dir,'.gxtxt_plotmeta',[meta_name '.ini']));catch;end_try_catch
      warning('GXTXT:PlotMetadata','Plot metadata failed for %s: %s',target,err.message);
    end_try_catch
    if(isappdata(fig,'gxtxt_render_settings_context'))
      % The producing Plot owner completes all requested outputs before the
      % original File Publication authority commits the PNG/manifest pair.
      context=getappdata(fig,'gxtxt_render_settings_context');
      presentation=gxtxt_plot_render_settings_capture(fig,context,dpi,device,tmp);
      setappdata(fig,'gxtxt_render_settings_pending',struct('png',tmp,'target',target,'presentation',presentation));
      tmp='';
    else
      [ok,msg] = movefile(tmp,target,'f');
      if (!ok), error('GXTXT:PNGReplace','Unable to replace %s: %s',target,msg); endif
    endif
  unwind_protect_cleanup
    if (exist(tmp,'file') == 2), unlink(tmp); endif
  end_unwind_protect
endfunction

function print_raster(fig,path,dpi,device,python)
  if(strcmp(device,'png'))
    if(strcmpi(graphics_toolkit(fig),'gnuplot'))
      units=get(fig,'paperunits');
      unwind_protect
        set(fig,'paperunits','inches');paper=get(fig,'paperposition');
      unwind_protect_cleanup
        set(fig,'paperunits',units);
      end_unwind_protect
      % GNUplot's integer EPS BoundingBox loses fractional physical points.
      % Keep the same untrimmed original PostScript/font preparation and the
      % same Ghostscript renderer, but declare its exact requested pixel media.
      points=paper(3:4)*72;
      if(any(abs(points-round(points))>1e-9))
        dimensions=round(paper(3:4)*round(dpi));
        if(any(!isfinite(dimensions))||any(dimensions<1)||any(dimensions>32768))
          error('GXTXT:PNGRaster','Requested PNG dimensions exceed the bounded raster canvas');
        endif
        eps_path=[path '.gxtxt.eps'];
        unwind_protect
          gxtxt_plot_print(fig,eps_path,'-depsc2','-loose','-nosvgconvert');
          ghostscript=getenv('GSC');
          if(!isempty(ghostscript)&&exist(ghostscript,'file')!=2),ghostscript=file_in_path(getenv('PATH'),ghostscript);endif
          if(isempty(ghostscript)),ghostscript=file_in_path(getenv('PATH'),'gs');endif
          if(isempty(ghostscript)),error('GXTXT:PNGRaster','The configured Ghostscript renderer is unavailable');endif
          command=sprintf('%s -dQUIET -dNOPAUSE -dBATCH -dSAFER -dAutoRotatePages=/None -sDEVICE=png16m -dLanguageLevel=2 -dTextAlphaBits=4 -dGraphicsAlphaBits=1 -r%dx%d -g%dx%d -dFIXEDMEDIA -dEPSCrop -sOutputFile=%s %s', ...
            shell_quote(ghostscript),round(dpi),round(dpi),dimensions(1),dimensions(2),shell_quote(path),shell_quote(eps_path));
          [status,output]=system(command);
          if(status!=0),error('GXTXT:PNGRaster','Original Ghostscript rasterization failed: %s',output);endif
        unwind_protect_cleanup
          if(exist(eps_path,'file')==2),unlink(eps_path);endif
        end_unwind_protect
        return;
      endif
    endif
    gxtxt_plot_print(fig,path,'-dpng',sprintf('-r%d',round(dpi)));return;
  endif
  if(!strcmpi(graphics_toolkit(fig),'gnuplot')),error('GXTXT:PNGDevice','pngcairo requires the configured GNUplot toolkit');endif
  units=get(fig,'units');set(fig,'units','pixels');position=get(fig,'position');set(fig,'units',units);
  paperunits=get(fig,'paperunits');paperposition=get(fig,'paperposition');papersize=get(fig,'papersize');papermode=get(fig,'paperpositionmode');
  fonts=findall(fig,'-property','fontsize');sizes=get(fonts,'fontsize');if(!iscell(sizes)),sizes={sizes};endif
  fontunits=get(fonts,'fontunits');if(!iscell(fontunits)),fontunits={fontunits};endif
  fontnames=get(fonts,'fontname');if(!iscell(fontnames)),fontnames={fontnames};endif
  alpha=gxtxt_plot_has_line_opacity(fig);
  strokes=findall(fig,'-property','linewidth');widths=get(strokes,'linewidth');if(!iscell(widths)),widths={widths};endif
  markers=findall(fig,'-property','markersize');marksizes=get(markers,'markersize');if(!iscell(marksizes)),marksizes={marksizes};endif
  axes_mask=arrayfun(@(h) strcmp(get(h,'type'),'axes'),fonts);order=[find(axes_mask(:));find(!axes_mask(:))];points=zeros(size(fonts));modes=cell(size(fonts));
  for k=1:numel(fonts),if(isprop(fonts(k),'fontsizemode')),modes{k}=get(fonts(k),'fontsizemode');endif;endfor
  unwind_protect
    % Cairo's raster terminal uses a 72-point canvas. Avoid print -S's unrelated
    % automatic font scaling; retain exact pixels and the requested final DPI.
    set(fig,'paperunits','inches','paperposition',[0 0 position(3)/72 position(4)/72],'papersize',position(3:4)/72,'paperpositionmode','manual');
    for k=1:numel(fonts),set(fonts(k),'fontunits','points');points(k)=get(fonts(k),'fontsize');endfor
    % Snapshot before changing parent axes: their font listeners also update
    % child labels. Pango's raster text uses 96 dpi; preserve the requested final
    % px/pt scale without print -S's figure-width font multiplier.
    for k=order(:)',set(fonts(k),'fontsize',points(k)*dpi/96);endfor
    if(alpha)
      % The original PNG path uses PostScript's Helvetica fallback and its
      % half-point stroke / three-point marker bases. Cairo's raster bases
      % are one pixel / six pixels. Preserve those physical display units.
      for k=1:numel(fonts),if(ishandle(fonts(k))&&(isempty(fontnames{k})||strcmp(fontnames{k},'*'))),set(fonts(k),'fontname','Helvetica');endif;endfor
      for k=1:numel(strokes),if(ishandle(strokes(k))),set(strokes(k),'linewidth',widths{k}*dpi/144);endif;endfor
      for k=1:numel(markers),if(ishandle(markers(k))),set(markers(k),'markersize',marksizes{k}*dpi/144);endif;endfor
    endif
    if(gxtxt_plot_has_line_opacity(fig)),gxtxt_plot_print_line_opacity(fig,path,'pngcairo',python);
    else gxtxt_plot_print(fig,path,'-dpngcairo');endif
  unwind_protect_cleanup
    if(alpha)
      for k=1:numel(strokes),if(ishandle(strokes(k))),set(strokes(k),'linewidth',widths{k});endif;endfor
      for k=1:numel(markers),if(ishandle(markers(k))),set(markers(k),'markersize',marksizes{k});endif;endfor
      for k=1:numel(fonts),if(ishandle(fonts(k))),set(fonts(k),'fontname',fontnames{k});endif;endfor
    endif
    for k=order(:)',if(ishandle(fonts(k))),set(fonts(k),'fontunits',fontunits{k},'fontsize',sizes{k});endif;endfor
    for k=order(:)',if(ishandle(fonts(k))&&!isempty(modes{k})),set(fonts(k),'fontsizemode',modes{k});endif;endfor
    set(fig,'paperunits',paperunits,'paperposition',paperposition,'papersize',papersize,'paperpositionmode',papermode);
  end_unwind_protect
endfunction

function q=shell_quote(value)
  q=['''' strrep(value,'''','''\''''') ''''];
endfunction
