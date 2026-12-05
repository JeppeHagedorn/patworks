function [count,minimumWidth]=liveOutputs(file,expected,clean)
    %liveOutputs - Check saved Live Editor outputs using native XML parsing
    %   [COUNT,MINIMUMWIDTH] = liveOutputs(FILE,EXPECTED,CLEAN) checks a
    %   trusted local MLX archive. CLEAN requires no saved output; otherwise
    %   every saved figure must have a PNG preview at least 800 pixels wide.
    %
    %   See also unzip, xmlread
    folder=tempname;mkdir(folder);
    cleanup=onCleanup(@()rmdir(folder,'s')); %#ok<NASGU>
    unzip(file,folder);
    output=fullfile(folder,'matlab','output.xml');
    count=0;minimumWidth=0;
    if ~isfile(output)
        assert(clean,'patworks:learn:MissingOutputs','Executed live output is missing.');
        return
    end
    document=xmlread(output);
    nodes=document.getElementsByTagName('type');kinds=strings(nodes.getLength(),1);
    for index=1:numel(kinds)
        kinds(index)=string(nodes.item(index-1).getTextContent());
    end
    assert(~any(kinds=="error"),'patworks:learn:SavedError','Live output contains an error.');
    count=sum(kinds=="figure");
    assert(count>=expected,'patworks:learn:SavedFigures', ...
        'The Live Editor must save at least one output per source figure.');
    if clean
        assert(isempty(kinds),'patworks:learn:SavedOutput', ...
            'Clean distributed live scripts must have no saved execution output.');
        return
    end
    uris=document.getElementsByTagName('figureUri');
    assert(uris.getLength()==count,'patworks:learn:MissingFigureImage', ...
        'Each saved live figure needs a preview image.');
    widths=zeros(count,1);
    for index=1:count
        uri=string(uris.item(index-1).getTextContent());prefix="data:image/png;base64,";
        assert(startsWith(uri,prefix),'patworks:learn:ImageFormat','Expected a saved PNG figure preview.');
        bytes=matlab.net.base64decode(extractAfter(uri,strlength(prefix)));
        assert(numel(bytes)>=24 && isequal(reshape(bytes(1:8),1,[]), ...
            uint8([137 80 78 71 13 10 26 10])), ...
            'patworks:learn:InvalidPreview','Invalid saved PNG preview.');
        widths(index)=double(reshape(bytes(17:20),1,4))*[16777216;65536;256;1];
    end
    minimumWidth=min(widths);
    assert(~isempty(minimumWidth) && minimumWidth>=800, ...
        'patworks:learn:InlineFigureTooSmall','Saved live figures must be at least 800 pixels wide.');
end
