function attachDataTips(handle,rows,options)
    %attachDataTips - Configure rich interactive DataTip rows on plot objects
    %   attachDataTips(H,ROWS) replaces or appends DataTipTextRow entries on
    %   graphics primitive H when supported in MATLAB R2026b. A string value
    %   is always text to show; a character vector may name a data property.
    arguments
        handle
        rows cell
        options.ReplaceXY (1,1) logical = false
        options.XLabel (1,1) string = ""
        options.YLabel (1,1) string = ""
    end
    if isempty(handle) || ~isscalar(handle) || ~isgraphics(handle) || ~isprop(handle,'DataTipTemplate')
        return
    end
    try %#ok<TRYNC>
        tpl = handle.DataTipTemplate;
        if isempty(tpl), return; end
        existing = tpl.DataTipRows;
        if strlength(options.XLabel)>0 && numel(existing)>=1
            existing(1).Label = char(options.XLabel);
        end
        if strlength(options.YLabel)>0 && numel(existing)>=2
            existing(2).Label = char(options.YLabel);
        end
        if options.ReplaceXY
            newRows = matlab.graphics.datatip.DataTipTextRow.empty(1,0);
        else
            newRows = reshape(existing,1,[]);
        end
        nPoints = numel(handle.XData);
        for k = 1:size(rows,1)
            lbl = char(string(rows{k,1}));
            val = rows{k,2};
            if isscalar(val) && nPoints > 1 && (isstring(val) || ischar(val) || isnumeric(val))
                val = repmat(string(val),nPoints,1);
            elseif isstring(val) && isscalar(val)
                % dataTipTextRow reads a string scalar as a property name.
                text = val;
                val = @(~) text;
            end
            if numel(val) == nPoints || ischar(val)
                newRows(end+1) = dataTipTextRow(lbl,val); %#ok<AGROW>
            end
        end
        tpl.DataTipRows = newRows;
        tpl.Interpreter = 'none';
    end
end
