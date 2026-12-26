function reference = makeSpeedupFixture(options)
    %makeSpeedupFixture - Write the reference results of version 1.2.0 (baseline only)
    %   REFERENCE = makeSpeedupFixture(Root=R, Output=F) runs the fits of
    %   testSupport.speedupResults with the checkout of version 1.2.0 in
    %   folder R and writes them to the JSON file F. The tests of the
    %   speed-ups made after 1.2.0 compare with this file, stored as
    %   tests/fixtures/speedup_reference.json.
    %
    %   It refuses to run on any other code and has no option to override
    %   that: patworks:benchmark:WrongBaseline is raised unless the commit
    %   checked out in R is the BaselineCommit of testSupport.speedupCases
    %   and +patworks has no local change, and
    %   patworks:benchmark:SeveralCheckouts when a second PATworks is on the
    %   path or in the current folder (see useCheckout). Values of changed
    %   code can therefore not be stored under the name of 1.2.0. To take
    %   another baseline, edit the constant; the change shows in the diff.
    %
    %   The inputs and the definition of the stored numbers come from the
    %   tests folder next to this file, not from R. The "fixture" job of
    %   .github/workflows/speedup-benchmark.yml checks both commits out and
    %   calls this function; run it in a new MATLAB:
    %
    %   Example:
    %       % head/ is the current checkout, release120/ the 1.2.0 commit
    %       addpath("head/tools");
    %       makeSpeedupFixture(Root="release120", Output="speedup_reference.json");
    %
    %   See also testSupport.speedupCases, testSupport.speedupReference
    arguments
        options.Root (1,1) string = ""
        options.Output (1,1) string = ""
    end
    if options.Root == "" || options.Output == ""
        error('patworks:benchmark:Options', 'Give Root (the 1.2.0 checkout) and Output (the JSON file).');
    end
    originalPath = path;
    restorePath = onCleanup(@() path(originalPath));
    addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'tests'));
    cases = testSupport.speedupCases();

    [root, commit] = useCheckout(options.Root);
    if commit ~= cases.BaselineCommit
        error('patworks:benchmark:WrongBaseline', ...
            '%s has commit %s checked out; the fixture holds values of commit %s (1.2.0) only.', ...
            root, commit, cases.BaselineCommit);
    end
    [status, changes] = system(sprintf('git -C "%s" status --porcelain -- +patworks', root));
    if status ~= 0 || strlength(strtrim(string(changes))) > 0
        error('patworks:benchmark:WrongBaseline', ...
            '+patworks in %s is not the unchanged code of version 1.2.0:\n%s', root, changes);
    end

    reference = struct();
    reference.Provenance = struct('Commit', commit, 'MATLAB', string(version), ...
        'Architecture', string(computer('arch')), ...
        'DateUTC', string(datetime('now', TimeZone='UTC'), 'yyyy-MM-dd HH:mm:ss'));
    for name = cases.Blocks
        fprintf('Computing %s with %s ...\n', name, root);
        reference.(name) = struct('InputCheck', cases.(name).InputCheck, ...
            'Values', testSupport.speedupResults(name));
    end

    id = fopen(options.Output, 'w', 'n', 'UTF-8');
    if id < 0
        error('patworks:benchmark:Report', 'Cannot write %s.', options.Output);
    end
    fprintf(id, '%s\n', testSupport.encodeSpeedupReference(reference));
    fclose(id);
    for name = cases.Blocks
        testSupport.speedupReference(name, File=options.Output);   % readable and complete
    end
    fprintf('Wrote %s (commit %s, MATLAB %s).\n', options.Output, commit, version);
    clear restorePath
end
