function value=instrumentText(bytes)
    %instrumentText - Decode null-terminated Latin-1 instrument text
    last=find(bytes==0,1);
    if ~isempty(last),bytes=bytes(1:last-1);end
    value=string(char(reshape(bytes,1,[])));
end
