function [code, numbers, skipped] = markdownBlocks(file)
    %markdownBlocks - The runnable ```matlab blocks of a markdown file
    %   [CODE, NUMBERS, SKIPPED] = testSupport.markdownBlocks(FILE) returns
    %   the blocks to run, in order, their numbers in the file and the
    %   number of blocks left out. A block directly after an HTML comment
    %   that starts "not run" is left out, and so is one after
    %   "<!-- needs Statistics -->" where the Statistics and Machine
    %   Learning Toolbox is not licensed. A line that opens a file with
    %   web(file) is replaced by a check that the file exists.
    %
    %   See also testSupport.runMarkdownBlocks, GuideExamplesTest, SkillExamplesTest
    text = regexprep(fileread(file), '\r\n', '\n');
    tokens = regexp(text, '(<!--[^\n]*-->[ \t]*\n)?[ \t]*```matlab\n(.*?)```', 'tokens');
    code = strings(0, 1);
    numbers = zeros(0, 1);
    skipped = 0;
    hasStatistics = license('test', 'Statistics_Toolbox') && ~isempty(which('candexch'));
    for k = 1:numel(tokens)
        marker = tokens{k}{1};
        if ~isempty(regexp(marker, '<!--\s*not run', 'once')) || ...
                (~hasStatistics && ~isempty(regexp(marker, '<!--\s*needs Statistics', 'once')))
            skipped = skipped + 1;
            continue
        end
        block = string(tokens{k}{2});
        % Open no browser: check that the report the block wrote exists.
        block = regexprep(block, '(?m)^(\s*)web\((.*)\)\s*$', '$1assert(isfile($2), "The report file was not written.")');
        code(end + 1, 1) = block; %#ok<AGROW>
        numbers(end + 1, 1) = k; %#ok<AGROW>
    end
end
