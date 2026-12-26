function info = coloring(values,count,mode,colormap)
    %coloring - Resolve categorical or continuous sample colors
    info = struct('IsCategorical',false,'Colormap','viridis', ...
        'Colors',zeros(0,3),'Groups',[],'Categories',strings(0,1));
    info.Values = values;
    if ~isempty(values)
        if ~isvector(values) || numel(values)~=count
            error('patworks:plotting:InvalidColors','ColorBy must contain one value per sample.');
        end
        [uniqueValues,~,groups] = unique(values(:));
        if isempty(mode) || strlength(string(mode))==0
            if isstring(values) || iscellstr(values) || ischar(values) || iscategorical(values) || islogical(values)
                info.IsCategorical = true;
            elseif isinteger(values)
                info.IsCategorical = numel(uniqueValues)<=10;
            else
                info.IsCategorical = numel(uniqueValues)<=5 && any(accumarray(groups,1)>1);
            end
        else
            mustBeMember(string(mode),["continuous","categorical"]);
            info.IsCategorical = string(mode)=="categorical";
        end
        if info.IsCategorical
            info.Groups = groups;
            info.Categories = string(uniqueValues);
            info.Colormap = 'tab10';
        elseif ~isnumeric(values) || any(~isfinite(values))
            error('patworks:plotting:InvalidColors','Continuous ColorBy must be finite numeric values.');
        end
    end
    if ~isempty(colormap) && (isnumeric(colormap) || strlength(string(colormap))>0)
        info.Colormap = colormap;
    end
    if ~isempty(values)
        map = patworks.plotting.internal.colorMap(info.Colormap);
        if info.IsCategorical
            if ~isnumeric(info.Colormap) && any(strcmpi(string(info.Colormap), ...
                    ["tab10","tableau10","vega10","tab10_classic"]))
                % The qualitative maps: one colour after the other.
                info.Colors = map(mod(info.Groups-1,size(map,1))+1,:);
                return
            end
            positions = (info.Groups-1)/numel(info.Categories);
        else
            spread = double(max(values)-min(values));
            positions = zeros(numel(values),1);
            if spread>0
                positions = (double(values(:))-double(min(values)))/spread;
            end
        end
        info.Colors = patworks.plotting.internal.sampleColors(positions,map);
    end
end
