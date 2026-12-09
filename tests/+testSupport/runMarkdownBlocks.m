function [zzFailures, zzSeconds] = runMarkdownBlocks(zzCode, zzNumbers)
    %runMarkdownBlocks - Run code blocks in one workspace and collect every failure
    %   [FAILURES, SECONDS] = testSupport.runMarkdownBlocks(CODE, NUMBERS)
    %   runs the blocks CODE (testSupport.markdownBlocks) serially in this
    %   function's workspace, so later blocks see the variables of earlier
    %   ones. Every block runs even after an earlier one fails; FAILURES
    %   has one line per failed block with its number, first line, error
    %   message and identifier.
    %
    %   See also testSupport.markdownBlocks
    zzScope = patworks.internal.serialExecutionScope(1); %#ok<NASGU>
    zzFailures = strings(0, 1);
    zzSeconds = zeros(numel(zzCode), 1);
    for zzK = 1:numel(zzCode)
        zzStart = tic;
        try
            evalc(char(zzCode(zzK)));
        catch zzError
            zzLines = splitlines(strtrim(zzCode(zzK)));
            zzFailures(end + 1, 1) = sprintf("  block %d (%s): %s [%s]", zzNumbers(zzK), ...
                zzLines(1), zzError.message, zzError.identifier); %#ok<AGROW>
        end
        zzSeconds(zzK) = toc(zzStart);
    end
end
