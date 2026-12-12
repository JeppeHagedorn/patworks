function design = defaultSplits(count, options)
    %defaultSplits - The cross-validation design every app window uses when given none
    %   DESIGN = patworks.app.internal.defaultSplits(N) returns the default
    %   splits of N rows (the calibration rows of a window) and the
    %   makeSplits call that makes them, so that the window and its
    %   generated code use the same design:
    %
    %     - venetian blinds with 5 splits (fewer only when there are fewer
    %       than 5 samples, or classes with fewer than 5 samples);
    %     - when the SampleIDs repeat (replicate scans), Groups=SampleIDs:
    %       the scans of one specimen stay in one split (in venetian order
    %       of their first scan), so no specimen is in training and test;
    %     - with Classes (classification), Labels=Classes: every class is
    %       spread over all splits (venetian blinds within each class).
    %   Classes and replicates together use both: whole specimens, spread
    %   by class (a specimen takes the class of its scans).
    %
    %   Every design is made by patworks.modelSelection.makeSplits with
    %   public options only, so the code is the same call.
    %
    %   Options:
    %       SampleIDs  - one ID per row (default none)
    %       Classes    - one class per row (default none)
    %
    %   DESIGN fields:
    %       Splits    - the makeSplits struct array
    %       Call      - @(COUNT, IDS, CLASSES) the makeSplits call as text
    %                   (no "splits = ", no semicolon), given how the
    %                   script writes N, the SampleIDs and the classes
    %       Label     - a short description for the window
    %       NumFolds  - the number of splits
    %       Grouped   - true when the scans of a SampleID are kept together
    %       Stratified - true when the splits are balanced by class
    %
    %   See also patworks.modelSelection.makeSplits, patworks.app.CVScheme

    arguments
        count (1,1) {mustBeNumeric, mustBeInteger, mustBePositive}
        options.SampleIDs = []
        options.Classes = []
    end
    count = double(count);
    units = (1:count).';
    grouped = false;
    if ~isempty(options.SampleIDs)
        [~, ~, codes] = unique(string(options.SampleIDs(:)), 'stable');
        if max(codes) < count
            units = codes;
            grouped = true;
        end
    end
    unitCount = max(units);
    folds = min(5, unitCount);
    stratified = ~isempty(options.Classes);
    if stratified
        [classNames, ~, classCodes] = unique(string(options.Classes(:)), 'stable');
        % makeSplits gives a group the class of its first-coded label.
        unitClass = accumarray(units, classCodes, [unitCount, 1], @min);
        perClass = accumarray(unitClass, 1, [numel(classNames), 1]);
        smallest = min(perClass(perClass > 0));
        if smallest < 2
            % One sample (specimen) of a class can never be both trained
            % on and tested, and makeSplits needs NumFolds >= 2 of each.
            error('patworks:app:ClassSize', ...
                ['Every class needs at least two samples (specimens: replicate scans count once) ' ...
                'for cross-validation; %s has fewer. Merge or exclude that class, ' ...
                'or pass Splits= that do not balance by class (in the CV scheme window: no Classes).'], ...
                strjoin(classNames(perClass < 2).', ", "));
        end
        folds = min(folds, smallest);
    end

    args = {'Method', 'venetian', 'NumFolds', folds};
    label = "venetian blinds, " + folds + " splits";
    if grouped
        args = [args, {'Groups', options.SampleIDs}];
        label = label + ", replicates of a SampleID together";
    end
    if stratified
        args = [args, {'Labels', options.Classes}];
        label = label + ", stratified by class";
    end
    splits = patworks.modelSelection.makeSplits(count, args{:});
    design = struct('Splits', splits, 'Label', label, 'NumFolds', folds, ...
        'Grouped', grouped, 'Stratified', stratified);
    design.Call = @(countCode, idsCode, classesCode) ...
        callText(folds, grouped, stratified, countCode, idsCode, classesCode);
end

function text = callText(folds, grouped, stratified, countCode, idsCode, classesCode)
    % The makeSplits call of the design, with the script's names.
    text = "patworks.modelSelection.makeSplits(" + countCode + ...
        ", Method=""venetian"", NumFolds=" + folds;
    if grouped
        text = text + ", Groups=" + idsCode;
    end
    if stratified
        text = text + ", Labels=" + classesCode;
    end
    text = text + ")";
end
