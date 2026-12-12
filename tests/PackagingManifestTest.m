classdef PackagingManifestTest < matlab.unittest.TestCase
    %PackagingManifestTest - buildUtilities/tbxManifest matches the tree
    %   The package CI job (buildToolbox + smokePackagedToolbox) runs only
    %   for tags, on request and for [package] pushes. These checks run on
    %   every push: every allowlisted file exists, every file named by
    %   exact path exists, every runtime resource and documentation-browser
    %   file is allowlisted, shipped guides link only to shipped files and
    %   contributor material (docs/design, tests, tools) never ships.

    properties
        Root string
        Included string
        Manifest struct
    end

    methods (TestClassSetup)
        function readManifest(testCase)
            testCase.Root = string(fileparts(fileparts(mfilename('fullpath'))));
            testCase.applyFixture(matlab.unittest.fixtures.PathFixture( ...
                fullfile(testCase.Root, 'buildUtilities')));
            testCase.Manifest = tbxManifest();
            testCase.Included = replace(testCase.Manifest.included, filesep, '/');
        end
    end

    methods (Test, TestTags = {'Packaging'})
        function everyAllowlistedFileExists(testCase)
            missing = testCase.Included(~isfile(fullfile(testCase.Root, testCase.Included)));
            testCase.verifyEmpty(missing, "Allowlisted files that do not exist: " + strjoin(missing, ", "));
        end

        function everyFileNamedByPathExistsAndShips(testCase)
            named = testCase.Manifest.named;
            missing = named(~isfile(fullfile(testCase.Root, named)));
            testCase.verifyEmpty(missing, "tbxManifest names files that no longer exist: " + strjoin(missing, ", "));
            testCase.verifyEmpty(setdiff(named, testCase.Included));
        end

        function contributorMaterialNeverShips(testCase)
            files = testCase.Included;
            excluded = startsWith(files, ["docs/design/" "tests/" "tools/" "buildUtilities/" ...
                "artifacts/" "release/" ".claude/" ".github/"]) | ...
                endsWith(lower(files), [".py" ".pyc" ".asv"]);
            testCase.verifyEmpty(files(excluded), "Excluded material in the manifest: " + strjoin(files(excluded), ", "));
        end

        function everyPackageResourceShips(testCase)
            % Runtime resources next to the code (JSON, CSV, MAT, icons...)
            % are loaded by path at run time: each one must be allowlisted.
            missing = testCase.unlisted("+patworks");
            testCase.verifyEmpty(missing, "Package files missing from tbxManifest: " + strjoin(missing, ", "));
        end

        function documentationBrowserAndSkillShipWhole(testCase)
            missing = [testCase.unlisted("doc/html"); ...
                testCase.unlisted("skills/patworks-matlab"); ...
                testCase.unlisted("docs/methods"); ...
                testCase.unlisted("third_party")];
            testCase.verifyEmpty(missing, "Shipped folders with unlisted files: " + strjoin(missing, ", "));
            testCase.verifyTrue(all(ismember(["info.xml" "doc/html/helptoc.xml" ...
                "doc/html/index.html" "doc/html/APPS.html" "functionSignatures.json"], ...
                testCase.Included)));
        end

        function everyAppWindowAndHelperShips(testCase)
            folders = ["+patworks/+app" "+patworks/+app/+internal" ...
                "+patworks/+diagnostics" "+patworks/+inspector"];
            for folder = folders
                files = dir(fullfile(testCase.Root, folder, '*.m'));
                testCase.assertNotEmpty(files, folder);
                expected = folder + "/" + string({files.name});
                testCase.verifyEmpty(setdiff(expected, testCase.Included), folder);
            end
        end

        function shippedGuidesLinkOnlyToShippedFiles(testCase)
            % A guide (Markdown or HTML) that ships may link relatively to a
            % repository file or folder only when it ships too (a folder:
            % when some file in it ships). Anything else, docs/design and
            % the developer files included, is linked by its GitHub URL
            % (https://github.com/JeppeHagedorn/patworks/blob/main/...), as
            % doc/html does; absolute URLs are not checked. docs/history
            % keeps its historic links.
            guides = testCase.Included(endsWith(testCase.Included, [".md" ".html"]) & ...
                ~startsWith(testCase.Included, "docs/history/"));
            problems = strings(0, 1);
            for guide = guides.'
                text = fileread(fullfile(testCase.Root, guide));
                tokens = regexp(text, '(?:\]\(|href="|src=")([^)"#<\s]+)', 'tokens');
                links = reshape(unique(string(cellfun(@(t) t{1}, tokens, 'UniformOutput', false))), 1, []);
                links = links(~contains(links, ":"));
                folder = fileparts(guide);
                for link = links
                    target = normalise(folder + "/" + link);
                    absolute = fullfile(testCase.Root, target);
                    if (isfile(absolute) && ~ismember(target, testCase.Included)) || ...
                            (isfolder(absolute) && strlength(target) > 0 && ...
                            ~any(startsWith(testCase.Included, target + "/")))
                        problems(end + 1, 1) = guide + " -> " + target; %#ok<AGROW>
                    end
                end
            end
            testCase.verifyEmpty(problems, "Shipped guides link to files that do not ship: " + strjoin(problems, ", "));
        end
    end

    methods (Access = private)
        function missing = unlisted(testCase, folder)
            files = dir(fullfile(testCase.Root, folder, '**', '*'));
            files = files(~[files.isdir]);
            relative = strings(numel(files), 1);
            for k = 1:numel(files)
                absolute = string(fullfile(files(k).folder, files(k).name));
                relative(k) = replace(extractAfter(absolute, strlength(testCase.Root) + 1), filesep, '/');
            end
            missing = setdiff(relative, testCase.Included);
            missing = missing(:);
        end
    end
end

function target = normalise(path)
    % Resolve "." and ".." in a relative repository path.
    parts = split(path, "/");
    kept = strings(0, 1);
    for part = parts.'
        if part == ".." && ~isempty(kept)
            kept(end) = [];
        elseif part ~= "." && part ~= ""
            kept(end + 1, 1) = part; %#ok<AGROW>
        end
    end
    target = strjoin(kept, "/");
end
