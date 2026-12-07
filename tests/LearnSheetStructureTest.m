classdef LearnSheetStructureTest < matlab.unittest.TestCase
    %LearnSheetStructureTest - Every Learn lesson follows the same outline
    %   A lesson opens with a title, an introduction and an outline, works
    %   through numbered sections, and ends with a Recap (what to remember)
    %   and Try this (what to do next). The text is checked as plain text, so
    %   the test needs no figures and runs nothing.

    properties (TestParameter)
        Sheet = lessonFiles()
    end

    methods (Test)
        function lessonFollowsTheOutline(testCase, Sheet)
            lines = splitlines(string(fileread(Sheet)));
            testCase.verifyTrue(startsWith(lines(1), "%[text] # "), "First line must be the title");
            testCase.verifyTrue(startsWith(lines(2), "%[text] ") && ~startsWith(lines(2), "%[text] #"), ...
                "The title must be followed by an introduction");
            testCase.verifyTrue(any(startsWith(lines, "%[text:tableOfContents]")), "No outline");

            headings = extractAfter(lines(startsWith(lines, "%[text] ## ")), "%[text] ## ");
            numbered = headings(~ismember(headings, ["Recap", "Try this"]));
            numbers = str2double(extractBefore(numbered, ". "));
            testCase.verifyEqual(numbers(:).', 1:numel(numbered), ...
                "Sections must be numbered 1, 2, 3, ... before Recap and Try this");
            testCase.assertGreaterThanOrEqual(numel(headings), 2);
            testCase.verifyEqual(headings(end-1:end).', ["Recap", "Try this"], ...
                "A lesson ends with Recap, then Try this");

            for name = ["Recap", "Try this"]
                bullets = sectionBullets(lines, name);
                testCase.verifyGreaterThanOrEqual(numel(bullets), 2, name + " needs at least two bullets");
            end
            testCase.verifyTrue(any(startsWith(strtrim(lines), "learnResult")), ...
                "A lesson returns its learnResult");

            % Try this is the last section and holds only text: all code,
            % learnResult included, comes before the Recap. Local functions
            % (which MATLAB requires at the end) and the appendix may follow.
            tryAt = find(lines == "%[text] ## Try this", 1);
            after = lines(tryAt+1:end);
            after = after(strlength(strtrim(after)) > 0 & ~startsWith(after, "%[text] - "));
            if ~isempty(after)
                testCase.verifyTrue(startsWith(after(1), ["function ", "%[appendix]"]), ...
                    "Only Try this bullets may follow its heading, not: " + after(1));
            end
            recapAt = find(lines == "%[text] ## Recap", 1);
            testCase.verifyLessThan(find(startsWith(strtrim(lines), "learnResult"), 1, "last"), recapAt, ...
                "learnResult must be computed before the Recap");
        end
    end
end

function files = lessonFiles()
    root = fileparts(fileparts(mfilename('fullpath')));
    listing = dir(fullfile(root, 'examples', 'learn', '*.m'));
    files = fullfile({listing.folder}, {listing.name});
    [~, names] = cellfun(@fileparts, files, 'UniformOutput', false);
    files = cell2struct(files, matlab.lang.makeValidName(names), 2);
end

function bullets = sectionBullets(lines, name)
    start = find(lines == "%[text] ## " + name, 1);
    bullets = strings(0, 1);
    for k = start + 1:numel(lines)
        if startsWith(lines(k), "%[text] - ")
            bullets(end+1, 1) = lines(k); %#ok<AGROW>
        elseif startsWith(lines(k), ["%%", "%[text] ## ", "%[appendix]"])
            break
        end
    end
end
