function g = groupSummary(cal, test, requested, splits, hasCV)
    %groupSummary - How the samples group into batches or replicates, and how sets and folds used them
    %   G = groupSummary(CAL,TEST,COLUMN,SPLITS,HASCV) reads the grouping of
    %   the samples from the sample metadata and states, in plain bullets,
    %   how the calibration set, the test set and the cross-validation folds
    %   treated it, so that a report never assumes independent samples
    %   silently.
    %
    %   The groups are Samples.(COLUMN). With COLUMN = "" the first of the
    %   Samples columns Batch, BatchID or Group is used (any letter case);
    %   without one, repeated SampleIDs in CAL are read as replicate scans of
    %   one sample; without those the samples are independent and the bullet
    %   says so. SPLITS is a struct array with TrainIndices and TestIndices
    %   (makeSplits output) or [] when the folds are not recorded; HASCV says
    %   whether the report shows a cross-validated result, also a pooled one.
    %
    %   G is a struct:
    %       Kind       - "column", "replicates" or "none"
    %       Column     - the Samples column used ("" for none)
    %       CalGroups, TestGroups - one label per row (empty when unknown)
    %       Table      - Group, Calibration, Test (rows per group and set);
    %                    empty unless Kind is "column"
    %       Bullets    - "- " lines for the checks of the summary
    %       HasTime    - CAL has a Samples column named Time
    %
    %   Errors: patworks:report:GroupColumn when COLUMN is not a Samples
    %   column of CAL with one text or numeric label per row.
    names = string(cal.Samples.Properties.VariableNames);
    n = cal.NumSamples;
    column = "";
    calGroups = strings(0, 1);
    if strlength(requested) > 0
        if ~any(names == requested)
            error('patworks:report:GroupColumn', 'CAL has no Samples column "%s" (it has %s).', ...
                requested, strjoin(names, ", "));
        end
        calGroups = groupLabels(cal.Samples.(requested), n);
        if isempty(calGroups)
            error('patworks:report:GroupColumn', ...
                'Samples.%s must hold one text, categorical or numeric label per sample.', requested);
        end
        column = requested;
    else
        for candidate = ["Batch", "BatchID", "Group"]
            hit = find(lower(names) == lower(candidate), 1);
            if ~isempty(hit)
                calGroups = groupLabels(cal.Samples.(names(hit)), n);
                if ~isempty(calGroups)
                    column = names(hit);
                    break
                end
            end
        end
    end

    kind = "none";
    word = "group";
    if strlength(column) > 0
        kind = "column";
    else
        identifiers = groupLabels(cal.Samples.SampleID, n);
        if ~isempty(identifiers) && numel(unique(identifiers)) < n
            kind = "replicates";
            column = "SampleID";
            calGroups = identifiers;
            word = "sample ID";
        end
    end

    testGroups = strings(0, 1);
    testHasColumn = false;
    if ~isempty(test) && kind ~= "none" && ...
            any(string(test.Samples.Properties.VariableNames) == column)
        testGroups = groupLabels(test.Samples.(column), test.NumSamples);
        testHasColumn = ~isempty(testGroups);
    end

    bullets = strings(0, 1);
    groupTable = table();
    switch kind
        case "none"
            bullets(end+1, 1) = "- Samples are treated as independent: the sample metadata hold no " + ...
                "batch or group column (Batch, BatchID or Group; name another with GroupColumn=) " + ...
                "and no repeated sample IDs, so nothing was grouped.";
        case "column"
            calNames = unique(calGroups, 'stable');
            calCounts = sum(calGroups == calNames.', 1).';
            if isscalar(calNames)
                sentence = "- The calibration samples form 1 group by Samples." + column + " (" + ...
                    calNames + ", " + n + " samples)";
            else
                sentence = "- The calibration samples form " + numel(calNames) + " groups by Samples." + ...
                    column + " (" + sizeRange(calCounts) + " samples per group)";
            end
            alone = calNames(calCounts == 1);
            if ~isempty(alone) && ~isscalar(calNames)
                sentence = sentence + "; " + numel(alone) + " with a single sample (" + ...
                    listed(alone) + ")";
            end
            bullets(end+1, 1) = sentence + ".";
            if ~isempty(test)
                if ~testHasColumn
                    bullets(end+1, 1) = "- The test set has no Samples." + column + " column, so it is " + ...
                        "not known whether its samples come from the calibration groups.";
                else
                    testNames = unique(testGroups, 'stable');
                    shared = testNames(ismember(testNames, calNames));
                    if isempty(shared) && isscalar(testNames)
                        bullets(end+1, 1) = "- The test set holds 1 whole group that is not in the " + ...
                            "calibration set (" + testNames + "): it estimates the performance on a " + ...
                            "new group.";
                    elseif isempty(shared)
                        bullets(end+1, 1) = "- The test set holds " + numel(testNames) + " whole groups " + ...
                            "that are not in the calibration set (" + listed(testNames) + "): it " + ...
                            "estimates the performance on a new group.";
                    else
                        bullets(end+1, 1) = "- " + numel(shared) + " of the " + numel(testNames) + ...
                            " test groups also occur in the calibration set (" + listed(shared) + ...
                            "): for these the test set describes new samples of a known group, " + ...
                            "not a new group.";
                    end
                end
            end
            allNames = unique([calGroups; testGroups], 'stable');
            calColumn = sum(calGroups == allNames.', 1).';
            testColumn = zeros(numel(allNames), 1);
            if testHasColumn
                testColumn = sum(testGroups == allNames.', 1).';
            end
            groupTable = table(allNames, calColumn, testColumn, ...
                'VariableNames', {'Group', 'Calibration', 'Test'});
            if isempty(test) || ~testHasColumn
                groupTable.Test = [];
            end
        case "replicates"
            calNames = unique(calGroups, 'stable');
            calCounts = sum(calGroups == calNames.', 1).';
            bullets(end+1, 1) = "- The calibration set has repeated sample IDs: " + numel(calNames) + ...
                " samples in " + n + " rows (" + sizeRange(calCounts) + ...
                " rows per sample ID); rows with the same ID are read as replicate scans of one sample.";
            if testHasColumn
                testNames = unique(testGroups, 'stable');
                shared = testNames(ismember(testNames, calNames));
                if isempty(shared)
                    bullets(end+1, 1) = "- No test sample ID occurs in the calibration set.";
                else
                    bullets(end+1, 1) = "- **Flag:** " + numel(shared) + " sample IDs occur in both the " + ...
                        "calibration and the test set (" + listed(shared) + "): replicate scans of a " + ...
                        "calibration sample are not an independent test.";
                end
            end
    end

    if kind ~= "none" && hasCV
        bullets(end+1, 1) = foldBullet(calGroups, splits, word);
    end
    hasTime = any(names == "Time");
    if hasTime
        bullets(end+1, 1) = "- Samples.Time is present: residuals are also shown against time under " + ...
            "Performance, to reveal drift.";
    end
    g = struct('Kind', kind, 'Column', column, 'CalGroups', calGroups, 'TestGroups', testGroups, ...
        'Table', groupTable, 'Bullets', bullets, 'HasTime', hasTime);
end

function bullet = foldBullet(groups, splits, word)
    % Whether any group has rows in both the training and the test part of a split.
    n = numel(groups);
    usable = isstruct(splits) && ~isempty(splits) && ...
        all(isfield(splits, {'TrainIndices', 'TestIndices'}));
    if usable
        for k = 1:numel(splits)
            both = [reshape(double(splits(k).TrainIndices), [], 1); ...
                reshape(double(splits(k).TestIndices), [], 1)];
            if isempty(both) || any(both < 1 | both > n | both ~= round(both))
                usable = false;
                break
            end
        end
    end
    if ~usable
        bullet = "- The cross-validation result does not record its folds for these samples, so " + ...
            "the report cannot tell whether a " + word + " was kept in one fold.";
        return
    end
    divided = strings(0, 1);
    for k = 1:numel(splits)
        inTest = unique(groups(splits(k).TestIndices));
        inTrain = unique(groups(splits(k).TrainIndices));
        divided = [divided; reshape(inTest(ismember(inTest, inTrain)), [], 1)]; %#ok<AGROW>
    end
    divided = unique(divided, 'stable');
    total = numel(unique(groups));
    if isempty(divided)
        bullet = "- Cross-validation kept every " + word + " in one fold (" + numel(splits) + ...
            " splits): the cross-validated result estimates the performance on a new " + word + ".";
    else
        bullet = "- **Flag:** cross-validation split " + numel(divided) + " of " + total + " " + word + ...
            "s between training and test (" + listed(divided) + "): the cross-validated result " + ...
            "is optimistic for a new " + word + ". Build the folds with makeSplits(n, " + ...
            "Method=""group"", Groups=...).";
    end
end

function labels = groupLabels(raw, n)
    % One text label per row, or empty when RAW cannot give one.
    labels = strings(0, 1);
    if ~(isnumeric(raw) || islogical(raw) || isstring(raw) || iscategorical(raw) || ...
            iscellstr(raw) || ischar(raw) || isdatetime(raw))
        return
    end
    if ischar(raw)
        raw = string(cellstr(raw));
    end
    if ~iscolumn(raw) || numel(raw) ~= n
        return
    end
    absent = reshape(ismissing(raw), [], 1);
    labels = reshape(string(raw), [], 1);
    labels(absent | ismissing(labels)) = "";
    labels(strlength(strip(labels)) == 0) = "(no label)";
end

function shown = sizeRange(counts)
    % "3" when every group has the same size, else "1 to 12".
    shown = string(min(counts));
    if max(counts) > min(counts)
        shown = shown + " to " + max(counts);
    end
end

function joined = listed(names)
    % "a, b, c" for up to six names, then "... and k more".
    names = reshape(names, 1, []);
    limit = 6;
    if numel(names) <= limit
        joined = strjoin(names, ", ");
    else
        joined = strjoin(names(1:limit), ", ") + " and " + (numel(names) - limit) + " more";
    end
end
