function h = contributions(model, data, sample, options)
    %contributions - Plot one sample's Q or T² contribution along the spectral axis
    %   H = patworks.plot.contributions(MODEL,D,SAMPLE) plots, for one
    %   sample of the SpectralData D, the contribution of each variable to
    %   its Q residual (the squared residual of the model reconstruction)
    %   along the spectral axis, with the mean contribution of the
    %   calibration samples as a grey reference line. It answers: why is
    %   this sample unusual, and where in the spectrum?
    %
    %   H = patworks.plot.contributions(MODEL,D,Row=K) plots row K of D.
    %
    %   SAMPLE is a SampleID: text, or a number when the SampleID column is
    %   numeric and holds it. A number that matches no SampleID is a row
    %   number. A number that is both a SampleID and a different row number
    %   (e.g. IDs 2, 4, 6 after d.role) errors with
    %   patworks:plot:AmbiguousSample: pass Row= or the ID as text.
    %
    %   Contributions come from patworks.diagnostics.modelContributions: Q
    %   contributions sum over the variables to the sample's Q residual, T²
    %   contributions to its Hotelling T². They are in the units of the
    %   model input (after preprocessing), on the axis the preprocessing
    %   leaves (e.g. a RangeSelector window).
    %
    %   Options:
    %       Row         - row number of D instead of SAMPLE
    %       Statistic   - "q" (default) or "t2"
    %       Calibration - SpectralData or matrix for the reference mean
    %                     (default: rows of D with Role "calibration", or D)
    %       Exclude     - N-by-2 axis ranges to shade
    %       Title, Subtitle, Parent, Visible
    %
    %   H.Data has one row per variable (Axis, Contribution, Amplitude,
    %   CalibrationMean); Amplitude is the signed residual (Q) or
    %   normalized score amplitude (T²) whose square is the contribution.
    %   H.Info holds SampleID, Row, Statistic, Total (the sample's Q or T²),
    %   CalibrationTotal (mean over calibration) and the Top5 axis values.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       model = fit(patworks.Pipeline({patworks.preprocessing.SNV(), ...
    %           patworks.regression.PLS(NumComponents=5)}), d.role("calibration"));
    %       test = d.role("test").where("Instrument", 2);
    %       m = patworks.plot.outlierMap(model, test, Calibration=d.role("calibration"));
    %       [~, worst] = max(m.Data.Q);
    %       patworks.plot.contributions(model, test, Row=worst, ...
    %           Calibration=d.role("calibration"));
    %
    %   See also patworks.plot.outlierMap, patworks.plot.distances,
    %       patworks.diagnostics.modelContributions
    arguments
        model
        data
        sample = []
        options.Row double {mustBeScalarOrEmpty, mustBeInteger, mustBePositive} = []
        options.Statistic (1,1) string {mustBeMember(options.Statistic, ["q","t2"])} = "q"
        options.Calibration = []
        options.Exclude (:,2) double = zeros(0, 2)
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    d = patworks.plot.internal.asData(data);
    row = sampleRow(d, sample, options.Row);
    [reference, referenceText] = patworks.plot.internal.bReference(d, options.Calibration);
    [~, estimator] = patworks.plot.internal.describeModel(model);
    if patworks.outliers.internal.modelKind(estimator) == ""
        error('patworks:plot:UnsupportedModel', ['Contributions need a fitted PCA or PLS model ' ...
            '(or a pipeline ending in one); got %s.'], class(estimator));
    end
    one = d.rows(row);
    own = patworks.diagnostics.modelContributions(model, one.X, Metadata=one.metadata());
    calibration = patworks.diagnostics.modelContributions(model, reference.X, ...
        Metadata=reference.metadata());
    if options.Statistic == "q"
        amplitude = own.QAmplitude;
        contribution = own.QContributions;
        calibrationMean = mean(calibration.QContributions, 1);
        total = own.QResiduals;
        calibrationTotal = mean(calibration.QResiduals);
        titleText = "Q contributions";
        yText = "Q contribution (model-input units²)";
    else
        if ~own.DefinedT2
            error('patworks:plot:UndefinedT2', ...
                'T² contributions are undefined for this model (zero score variance).');
        end
        amplitude = own.T2Amplitude;
        contribution = own.T2Contributions;
        calibrationMean = mean(calibration.T2Contributions, 1);
        total = own.HotellingT2;
        calibrationTotal = mean(calibration.HotellingT2);
        titleText = "T² contributions";
        yText = "T² contribution (dimensionless)";
    end
    if ~ismissing(options.Title)
        titleText = options.Title;
    end
    axisValues = double(reshape(own.XAxis, 1, []));
    xText = d.axisLabel();
    if ~keepsAxis(model, one.metadata())
        % No axis survived the preprocessing: AXISVALUES is the variable index.
        xText = "Model input variable (index)";
    end

    [fig, ax, owns] = patworks.plot.internal.canvas(options.Parent, "spectral", options.Visible);
    S = patworks.plotting.Style;
    graphics = struct();
    graphics.Excluded = patworks.plot.internal.shadeRegions(ax, options.Exclude);
    graphics.Reference = plot(ax, axisValues, calibrationMean, '-', 'Color', S.ReferenceColor, ...
        'LineWidth', 1.2, 'DisplayName', "Calibration mean");
    color = patworks.plot.internal.roleStyle("calibration", 1);
    sampleID = string(d.SampleID(row));
    graphics.Line = plot(ax, axisValues, contribution, '-', 'Color', color, ...
        'LineWidth', S.LineWidth, 'DisplayName', "Sample " + sampleID);
    ax.XLimitMethod = 'tight';
    graphics.Legend = patworks.plotting.internal.enableInteractiveLegend(ax, ...
        [graphics.Line; graphics.Reference], {char("Sample " + sampleID), 'Calibration mean'}, ...
        'Location', patworks.plotting.internal.chooseCorner(ax, ...
        Prefer=["northeast" "northwest" "north"]));
    statName = upper(options.Statistic);
    if statName == "T2"
        statName = "T²";
    end
    graphics.Metrics = patworks.plot.internal.card(ax, ...
        statName + " " + patworks.plot.internal.formatValue(total) + "  ·  calibration mean " + ...
        patworks.plot.internal.formatValue(calibrationTotal));
    subtitleText = options.Subtitle;
    if ismissing(subtitleText)
        subtitleText = "Sample " + sampleID + "  ·  " + ...
            patworks.plot.internal.bSubtitle(missing, model, d);
    end
    patworks.plot.internal.finish(ax, titleText, subtitleText, xText, yText);

    [~, ranked] = sort(contribution, 'descend');
    data = table(axisValues(:), contribution(:), amplitude(:), calibrationMean(:), ...
        'VariableNames', {'Axis', 'Contribution', 'Amplitude', 'CalibrationMean'});
    info = struct('SampleID', sampleID, 'Row', row, 'Statistic', options.Statistic, ...
        'Total', total, 'CalibrationTotal', calibrationTotal, ...
        'Top5', axisValues(ranked(1:min(5, numel(ranked)))), 'LimitReference', referenceText);
    h = patworks.plot.Plot(fig, ax, graphics, data, info, owns);
end

function kept = keepsAxis(model, metadata)
    % True when the preprocessing of MODEL passes an axis on to the model
    % input. The values cannot tell: 1:3 is both the index of three scores
    % and the first three points of an axis 1:p.
    [~, prefix] = patworks.outliers.internal.extractModel(model);
    for index = 1:numel(prefix)
        metadata = prefix{index}.transformMetadata(metadata);
    end
    kept = isfield(metadata, 'XAxis') && ~isempty(metadata.XAxis);
end

function row = sampleRow(d, sample, rowOption)
    % Row= is a row number; SAMPLE is a SampleID (text), or a number that is
    % a SampleID only when SampleID is numeric and matches, else a row number.
    if ~isempty(rowOption)
        if ~isempty(sample)
            error('patworks:plot:Sample', 'Give SAMPLE or Row=, not both.');
        end
        if rowOption > d.NumSamples
            error('patworks:plot:Sample', 'Row %d exceeds the %d samples.', rowOption, d.NumSamples);
        end
        row = rowOption;
        return
    end
    ids = d.SampleID;
    if isempty(sample)
        error('patworks:plot:Sample', 'Supply one SampleID, or a row number with Row=.');
    elseif (isstring(sample) || ischar(sample) || iscategorical(sample)) && isscalar(string(sample))
        hits = find(string(ids) == string(sample));
    elseif isnumeric(sample) && isscalar(sample)
        hits = [];
        if isnumeric(ids)
            hits = find(ids == sample);
        end
        isRow = sample == round(sample) && sample >= 1 && sample <= d.NumSamples;
        if isscalar(hits) && isRow && hits ~= sample
            error('patworks:plot:AmbiguousSample', ['%g is SampleID of row %d and also row number ' ...
                '%g; pass Row=%g for the row, or the SampleID as text.'], sample, hits, sample, sample);
        end
        if isempty(hits)
            if ~isRow
                error('patworks:plot:Sample', ...
                    'Sample %g is neither a SampleID nor a row number (1..%d).', sample, d.NumSamples);
            end
            hits = sample;
        end
    else
        error('patworks:plot:Sample', 'Supply one SampleID, or a row number with Row=.');
    end
    if isempty(hits)
        error('patworks:plot:Sample', 'No sample has SampleID "%s".', string(sample));
    elseif numel(hits) > 1
        error('patworks:plot:Sample', ['SampleID "%s" matches %d rows (%s); pass Row= ' ...
            'instead.'], string(sample), numel(hits), strjoin(string(hits(:).'), ", "));
    end
    row = hits;
end
