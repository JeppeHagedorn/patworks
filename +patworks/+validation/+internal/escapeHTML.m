function text = escapeHTML(text)
    %escapeHTML - Escape plain text for report markup
    text = string(text);
    text = replace(text,'&','&amp;');
    text = replace(text,'<','&lt;');
    text = replace(text,'>','&gt;');
    text = replace(text,'"','&quot;');
    text = replace(text,"'",'&#39;');
end
