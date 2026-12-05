function reviewStep(mode,number,heading,explanation)
    %reviewStep - Show the actual MATLAB statements for the upcoming decision
    guided = demoSupport.showSteps(mode);
    if ~guided && ~isstruct(mode)
        return
    end
    stack = dbstack('-completenames');
    code = sourceExcerpt(stack(2).file,number);
    if isstruct(mode)
        mode.OnStep(number,heading,explanation,code);
        mode = mode.Mode;
    end
    if ~guided
        return
    end
    if isequal(mode,true) && batchStartupOptionUsed
        error('patworks:demos:InteractiveOnly', ...
            'Use PauseBetweenSteps="echo" in batch or true in the Command Window.');
    end
    drawnow
    fprintf('\n%d. %s\n%s\n\n%s\n',number,heading,explanation,code);
    if isequal(mode,true) && number>1
        input(sprintf('Inspect the current result. Press Return to run step %d. ',number),'s');
    end
end

function code = sourceExcerpt(file,number)
    % Blocks quote executable source. Editing a method or parameter edits the lesson.
    lines = splitlines(string(fileread(file)));
    labels = strip(lines);
    tags = find(startsWith(labels,"% @demo "));
    taggedSteps = " "+extractAfter(labels(tags),"% @demo ")+" ";
    starts = tags(contains(taggedSteps," "+string(number)+" "));
    if isempty(starts)
        code = "";  % Unannotated third-party walkthroughs retain text-only narration.
        return
    end
    stops = find(labels=="% @end");
    parts = strings(numel(starts),1);
    for k = 1:numel(starts)
        nextStop = find(stops>starts(k),1);
        if isempty(nextStop)
            error('patworks:demos:StepSource','Missing %% @end in %s at line %d.',file,starts(k));
        end
        last = stops(nextStop);
        block = lines(starts(k)+1:last-1);
        nonempty = block(strlength(strip(block))>0);
        indent = min(strlength(nonempty)-strlength(strip(nonempty,'left')));
        if indent>0
            padded = strlength(block)>=indent;
            block(padded) = extractAfter(block(padded),indent);
        end
        parts(k) = join(block,newline);
    end
    code = join(parts,string(newline)+newline);
end
