function color = colorRgb(value)
    %colorRgb - Convert a colour specification to an RGB triple
    %   Numeric values and empty pass through. Supported text: "none",
    %   hex codes ("#RGB", "#RRGGBB", "#RRGGBBAA"), "C0".."C9" and "tab:<name>"
    %   (the PATworks tab10 palette), and the 148 CSS named colours (e.g.
    %   "orange", "steelblue", "darkgreen"; see cssColorTable). Single-letter
    %   MATLAB codes such as "k" and any other text are returned unchanged
    %   for MATLAB graphics to interpret.
    if isnumeric(value) || isempty(value)
        color = value;
        return
    end
    name = lower(strtrim(string(value)));
    if name=="none"
        color = 'none';
        return
    end
    if startsWith(name,"#")
        digits = char(extractAfter(name,1));
        if numel(digits)==3
            digits = reshape([digits;digits],1,[]);
        end
        if any(numel(digits)==[6 8]) && all(isstrprop(digits,'xdigit'))
            color = sscanf(digits(1:6),'%2x').'/255;
            return
        end
    end
    tab10 = patworks.plotting.internal.colorMap('tab10');
    if strlength(name)==2 && startsWith(name,"c") && ~isnan(str2double(extractAfter(name,1)))
        color = tab10(mod(str2double(extractAfter(name,1)),10)+1,:);
        return
    end
    tableauNames = ["tab:blue","tab:orange","tab:green","tab:red","tab:purple", ...
        "tab:brown","tab:pink","tab:gray","tab:olive","tab:cyan"];
    index = find(replace(name,"tab:grey","tab:gray")==tableauNames,1);
    if ~isempty(index)
        color = tab10(index,:);
        return
    end
    persistent cssNames cssRgb
    if isempty(cssNames)
        [cssNames, cssRgb] = patworks.plotting.internal.cssColorTable();
    end
    index = find(cssNames == replace(name," ",""), 1);
    if ~isempty(index)
        color = cssRgb(index,:);
    else
        color = char(value);
    end
end
