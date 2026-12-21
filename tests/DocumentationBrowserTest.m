classdef DocumentationBrowserTest < matlab.unittest.TestCase
    %DocumentationBrowserTest - doc/html is a complete, current rendering of docs/
    %   info.xml registers doc/html with the MATLAB documentation browser
    %   (Supplemental Software). The pages are generated from docs/*.md by
    %   tools/buildDocs.py; these tests check the registration, that every
    %   Contents entry and local link resolves, and, where Python is
    %   installed, that the committed pages match a fresh generation.

    properties
        Root
        Html
    end

    methods (TestClassSetup)
        function locate(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.Html = fullfile(testCase.Root, "doc", "html");
        end
    end

    methods (Test)
        function infoXmlPointsAtTheContents(testCase)
            info = readstruct(fullfile(testCase.Root, "info.xml"));
            testCase.verifyEqual(string(info.name), "PATworks");
            testCase.verifyEqual(string(info.help_location), "doc/html");
            testCase.verifyTrue(isfile(fullfile(testCase.Html, "helptoc.xml")));
            testCase.verifyTrue(isfile(fullfile(testCase.Html, "index.html")));
        end

        function registeringTheFolderIsWarningFree(testCase)
            % MATLAB validates info.xml when its folder is added to the path.
            copy = string(tempname);
            mkdir(fullfile(copy, "doc"));
            testCase.addTeardown(@() rmdir(copy, 's'));
            copyfile(fullfile(testCase.Root, "info.xml"), copy);
            copyfile(testCase.Html, fullfile(copy, "doc", "html"));
            testCase.addTeardown(@() rmpath(copy));
            testCase.verifyWarningFree(@() addpath(copy));
        end

        function everyContentsEntryAndLocalLinkResolves(testCase)
            toc = fileread(fullfile(testCase.Html, "helptoc.xml"));
            tokens = regexp(toc, 'target="([^"#]+)', 'tokens');
            targets = string([tokens{:}]);
            testCase.verifyNotEmpty(targets);
            % The first entry is the landing page.
            testCase.verifyEqual(targets(1), "index.html");
            for target = unique(targets)
                testCase.verifyTrue(isfile(fullfile(testCase.Html, target)), "Contents target " + target);
            end
            pages = dir(fullfile(testCase.Html, "**", "*.html"));
            for k = 1:numel(pages)
                page = fullfile(pages(k).folder, pages(k).name);
                text = fileread(page);
                tokens = regexp(text, '(?:href|src)="([^"#:]+)(?:#[^"]*)?"', 'tokens');
                links = string([tokens{:}]);
                for link = unique(links)
                    testCase.verifyTrue(isfile(fullfile(pages(k).folder, link)), ...
                        pages(k).name + " links to missing " + link);
                end
            end
        end

        function everyPageHasItsMarkdownSource(testCase)
            pages = dir(fullfile(testCase.Html, "**", "*.html"));
            for k = 1:numel(pages)
                relative = extractAfter(string(fullfile(pages(k).folder, pages(k).name)), ...
                    strlength(testCase.Html) + 1);
                source = replace(relative, ".html", ".md");
                source = replace(source, "index.md", "README.md");
                testCase.verifyTrue(isfile(fullfile(testCase.Root, "docs", source)), ...
                    "doc/html/" + relative + " has no docs/ source");
            end
        end

        function pagesMatchAFreshGeneration(testCase)
            python = findPython();
            testCase.assumeTrue(strlength(python) > 0, "Python 3 is not installed: generation not checked");
            command = sprintf('"%s" "%s" --check', python, fullfile(testCase.Root, "tools", "buildDocs.py"));
            [status, output] = system(command);
            testCase.verifyEqual(status, 0, "Run python3 tools/buildDocs.py and commit doc/html:" + newline + output);
        end
    end
end

function python = findPython()
    % First Python 3 on the system path, or "" when there is none.
    python = "";
    for candidate = ["python3", "python"]
        [status, output] = system(candidate + " --version");
        if status == 0 && startsWith(strtrim(string(output)), "Python 3")
            python = candidate;
            return
        end
    end
end
