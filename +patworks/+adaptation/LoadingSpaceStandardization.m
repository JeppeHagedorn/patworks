classdef LoadingSpaceStandardization < patworks.Transformer
    %LoadingSpaceStandardization - Standardise spectra to a reference temperature (LSS)
    %   OBJ = patworks.adaptation.LoadingSpaceStandardization(NumComponents=A)
    %   creates a loading space standardization (LSS) step (Chen, Morris and
    %   Martin 2005). It learns, from a designed set of the same samples
    %   measured at several temperatures, how the spectral loadings change
    %   with temperature, and transform then converts a spectrum measured at
    %   any temperature inside the designed range into the spectrum the
    %   sample would give at the reference temperature. The temperature may
    %   be any measured continuous external variable (pressure, flow, ...).
    %   Use it when the temperature of every spectrum is known and its effect
    %   is nonlinear (band shifts and broadening); EPO and GLSW need no
    %   temperature reading but only remove fixed directions.
    %
    %   Fit with FITTED = fit(OBJ, X, Y, Metadata=M). The designed set is
    %       M.XExternal           - designed spectra (same variables as X), with
    %       M.ExternalSampleIDs   - one sample label per XExternal row and
    %       M.ExternalTemperature - the temperature of each XExternal row
    %   or, when M.XExternal is absent, X itself with M.SampleIDs (a
    %   SpectralData supplies them) and M.Temperature. Every designed sample
    %   must be measured at every temperature level; replicate rows of one
    %   sample at one level are averaged. In a Pipeline the calibration
    %   spectra are X and the designed set goes in M.XExternal, as for EPO.
    %
    %   Apply with transform(FITTED, XNEW, Metadata=struct('Temperature', T)),
    %   T holding one temperature per row of XNEW (or one value for all rows).
    %   Pipeline, crossValidate and the searches pass and slice M.Temperature.
    %
    %   Options:
    %       NumComponents        - factors A of the loading model (default 2);
    %                              at least the number of independent spectral
    %                              contributions, the mean spectrum included
    %       PolynomialOrder      - order of the polynomial in temperature fitted
    %                              to every loading element (default 2); needs
    %                              at least PolynomialOrder+1 temperature levels
    %       ReferenceTemperature - temperature the spectra are converted to
    %                              (default []: the median of the designed
    %                              levels); must lie in the designed range
    %       TemperatureField     - name F of the per-row metadata field (default
    %                              "Temperature"); the designed block then uses
    %                              M.("External" + F)
    %       Extrapolation        - temperatures outside the designed range at
    %                              transform: "error" (default), "warn" or
    %                              "allow" (both extrapolate the polynomials)
    %       LevelTolerance       - designed temperatures closer than this to
    %                              their neighbour form one level, placed at
    %                              their mean (default 0: exact values)
    %
    %   Properties (after fit):
    %       TemperatureLevels    - 1-by-K designed temperature levels
    %       TemperatureRange     - [lowest highest] designed temperature
    %       EffectiveReferenceTemperature - reference temperature used
    %       TemperatureCenter    - midpoint of the designed levels (origin of
    %                              the polynomials)
    %       TemperatureScale     - half the span of the designed levels, so the
    %                              scaled temperature runs from -1 to 1
    %       Coefficients         - p-by-A-by-(PolynomialOrder+1) polynomial
    %                              coefficients of the loadings, ascending
    %                              powers of (T - TemperatureCenter)/TemperatureScale
    %       ReferenceLoadings    - p-by-A loadings at the reference temperature
    %       SingularValues       - singular values of the designed mean spectra
    %       NumDesignSamples     - number of designed samples
    %       DesignSource         - "XExternal" or "X"
    %
    %   Algorithm (Chen, Morris and Martin 2005, Anal. Chem. 77, 1376-1384, as
    %   restated by Chen and Martin 2007, J. Chemom. 21, 198-207, eqs 5-8):
    %   the designed spectra averaged over the K levels are decomposed by an
    %   uncentred SVD, Xmean = T*P'. With these scores the loadings at level k
    %   are P(t_k)' = pinv(T)*X(t_k), and a polynomial in temperature is fitted
    %   to every loading element. A spectrum x measured at t gets the scores
    %   s = x*pinv(P(t)') and becomes x + s*(P(t_ref) - P(t))', so the part of
    %   x outside the loadings is kept.
    %
    %   Notes:
    %       Nothing is centred: the mean spectrum is carried by the factors.
    %       P(t_ref) is taken from the fitted polynomials, so a spectrum at
    %       the reference temperature is returned unchanged and the reference
    %       need not be a designed level. Levels closer together than the
    %       noise allows give unstable polynomials; choose NumComponents and
    %       PolynomialOrder by cross-validating the downstream model.
    %       Errors (patworks:adaptation:...): MissingTemperature, MissingSampleIDs,
    %       InvalidTemperature, TemperatureSize, InvalidSampleIDs, SampleIDsSize,
    %       ExternalWidth, TooFewLevels, IncompleteDesign, TooManyComponents,
    %       ReferenceOutOfRange, TemperatureOutOfRange.
    %       Guide: docs/CALIBRATION_TRANSFER.md.
    %
    %   Example:
    %       wl = linspace(0, 1, 40);
    %       P0 = [exp(-((wl - 0.3)/0.1).^2); exp(-((wl - 0.7)/0.1).^2)];   % pure spectra
    %       P1 = 0.004*[exp(-((wl - 0.36)/0.08).^2); -exp(-((wl - 0.62)/0.08).^2)];   % change per degree
    %       conc = [1 0.2; 0.6 0.6; 0.2 1; 0.8 0.9];     % four designed samples
    %       ids = repelem((1:4)', 3);
    %       temps = repmat([20; 40; 60], 4, 1);          % each at three temperatures
    %       design = conc(ids, :)*P0 + (temps.*conc(ids, :))*P1;
    %       lss = patworks.adaptation.LoadingSpaceStandardization(NumComponents=2, ReferenceTemperature=40);
    %       lss = fit(lss, design, Metadata=struct('SampleIDs', ids, 'Temperature', temps));
    %       hot = [0.5 0.7]*(P0 + 55*P1);                 % a new sample measured at 55 degrees
    %       corrected = transform(lss, hot, Metadata=struct('Temperature', 55));
    %       errorBefore = max(abs(hot - [0.5 0.7]*(P0 + 40*P1)))
    %       errorAfter = max(abs(corrected - [0.5 0.7]*(P0 + 40*P1)))
    %
    %   See also patworks.preprocessing.EPO, patworks.preprocessing.GLSW,
    %   patworks.adaptation.PiecewiseDirectStandardization, patworks.Pipeline

    properties (SetAccess = private)
        NumComponents = 2 % Number of factors of the loading model
        PolynomialOrder = 2 % Polynomial order in temperature
        ReferenceTemperature = [] % Requested reference, empty for the median level
        TemperatureField = "Temperature" % Per-row metadata field name
        Extrapolation = "error" % "error", "warn" or "allow" outside the designed range
        LevelTolerance = 0 % Largest gap between temperatures of one level
        TemperatureLevels = [] % 1-by-K designed temperature levels
        TemperatureRange = [] % [lowest highest] designed temperature
        EffectiveReferenceTemperature = [] % Reference temperature used
        TemperatureCenter = [] % Midpoint of the levels (polynomial origin)
        TemperatureScale = [] % Half the span of the levels (polynomial unit)
        Coefficients = [] % p-by-A-by-(order+1) loading polynomials
        ReferenceLoadings = [] % p-by-A loadings at the reference temperature
        SingularValues = [] % Singular values of the designed mean spectra
        NumDesignSamples = 0 % Number of designed samples
        DesignSource = "" % "XExternal" or "X"
    end

    methods
        function obj = LoadingSpaceStandardization(options)
            arguments
                options.NumComponents (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.PolynomialOrder (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeInteger, mustBePositive} = 2
                options.ReferenceTemperature {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeScalarOrEmpty} = []
                options.TemperatureField (1,1) string {mustBeValidVariableName} = "Temperature"
                options.Extrapolation (1,1) string {mustBeMember( ...
                    options.Extrapolation, ["error", "warn", "allow"])} = "error"
                options.LevelTolerance (1,1) {mustBeNumeric, mustBeReal, ...
                    mustBeFinite, mustBeNonnegative} = 0
            end
            obj.NumComponents = double(options.NumComponents);
            obj.PolynomialOrder = double(options.PolynomialOrder);
            obj.ReferenceTemperature = double(options.ReferenceTemperature);
            obj.TemperatureField = options.TemperatureField;
            obj.Extrapolation = options.Extrapolation;
            obj.LevelTolerance = double(options.LevelTolerance);
        end
    end

    methods (Access = protected)
        function obj = fitWithContextCore(obj, X, ~, metadata)
            field = char(obj.TemperatureField);
            if isfield(metadata, 'XExternal') && ~isempty(metadata.XExternal)
                design = patworks.internal.matrix(metadata.XExternal);
                if size(design, 2) ~= size(X, 2)
                    error('patworks:adaptation:ExternalWidth', ...
                        'Metadata.XExternal must have the spectral width of X.');
                end
                idField = 'ExternalSampleIDs';
                temperatureField = ['External' field];
                obj.DesignSource = "XExternal";
            else
                design = X;
                idField = 'SampleIDs';
                temperatureField = field;
                obj.DesignSource = "X";
            end
            rowCount = size(design, 1);
            if ~isfield(metadata, temperatureField) || isempty(metadata.(temperatureField))
                error('patworks:adaptation:MissingTemperature', ...
                    ['Metadata.%s must hold the temperature of every designed ' ...
                     'spectrum. Pass the designed set (the same samples at several ' ...
                     'temperatures) as Metadata.XExternal with ExternalSampleIDs and ' ...
                     'External%s, or fit on it with SampleIDs and %s.'], ...
                    temperatureField, field, field);
            end
            if ~isfield(metadata, idField) || isempty(metadata.(idField))
                error('patworks:adaptation:MissingSampleIDs', ...
                    ['Metadata.%s must label the sample of every designed spectrum ' ...
                     '(rows with the same label are one sample at several ' ...
                     'temperatures). In a Pipeline, pass the designed set as ' ...
                     'Metadata.XExternal.'], idField);
            end
            temperature = temperatureVector(metadata.(temperatureField), rowCount, ...
                temperatureField, false);
            sampleIndex = sampleGroups(metadata.(idField), rowCount, idField);
            [levelIndex, levels] = temperatureLevels(temperature, obj.LevelTolerance);

            levelCount = numel(levels);
            sampleCount = max(sampleIndex);
            if levelCount < obj.PolynomialOrder + 1
                error('patworks:adaptation:TooFewLevels', ...
                    ['PolynomialOrder=%d needs at least %d temperature levels; the ' ...
                     'designed set has %d.'], obj.PolynomialOrder, ...
                    obj.PolynomialOrder + 1, levelCount);
            end
            cellIndex = sampleIndex + (levelIndex - 1)*sampleCount;
            membership = sparse(cellIndex, (1:rowCount).', 1, ...
                sampleCount*levelCount, rowCount);
            counts = full(sum(membership, 2));
            if any(counts == 0)
                incomplete = any(reshape(counts, sampleCount, levelCount) == 0, 2);
                error('patworks:adaptation:IncompleteDesign', ...
                    ['%d of %d designed samples are not measured at all %d temperature ' ...
                     'levels. Every sample must be measured at every level: remove ' ...
                     'incomplete samples, give set-point temperatures, or set ' ...
                     'LevelTolerance to merge nearly equal temperatures.'], ...
                    nnz(incomplete), sampleCount, levelCount);
            end
            if obj.NumComponents > min(sampleCount, size(design, 2))
                error('patworks:adaptation:TooManyComponents', ...
                    ['NumComponents (%d) cannot exceed the number of designed ' ...
                     'samples (%d) or variables (%d).'], obj.NumComponents, ...
                    sampleCount, size(design, 2));
            end
            cellMeans = (membership*design)./counts;
            cellMeans = permute(reshape(cellMeans, sampleCount, levelCount, []), [1 3 2]);

            reference = obj.ReferenceTemperature;
            if isempty(reference)
                reference = median(levels);
            elseif reference < levels(1) || reference > levels(end)
                error('patworks:adaptation:ReferenceOutOfRange', ...
                    ['ReferenceTemperature (%g) must lie within the designed ' ...
                     'temperature levels (%g to %g).'], reference, levels(1), levels(end));
            end
            [obj.Coefficients, obj.TemperatureCenter, obj.TemperatureScale, ...
                obj.SingularValues] = patworks.adaptation.internal.lssFit( ...
                cellMeans, levels, obj.NumComponents, obj.PolynomialOrder);
            obj.TemperatureLevels = levels.';
            obj.TemperatureRange = [min(temperature) max(temperature)];
            obj.EffectiveReferenceTemperature = reference;
            obj.ReferenceLoadings = patworks.adaptation.internal.lssLoadings( ...
                obj.Coefficients, (reference - obj.TemperatureCenter)/obj.TemperatureScale);
            obj.NumDesignSamples = sampleCount;
        end

        function Y = transformCore(obj, X)
            Y = obj.transformWithContextCore(X, struct());
        end

        function Y = transformWithContextCore(obj, X, metadata)
            field = char(obj.TemperatureField);
            if ~isfield(metadata, field) || isempty(metadata.(field))
                error('patworks:adaptation:MissingTemperature', ...
                    ['Pass the temperature of every spectrum: ' ...
                     'transform(fitted, X, Metadata=struct(''%s'', T)).'], field);
            end
            temperature = temperatureVector(metadata.(field), size(X, 1), field, true);
            outside = temperature < obj.TemperatureRange(1) | ...
                temperature > obj.TemperatureRange(2);
            if any(outside) && obj.Extrapolation ~= "allow"
                detail = sprintf(['%d spectra have a %s outside the designed range ' ...
                    '(%g to %g); observed %g to %g.'], nnz(outside), field, ...
                    obj.TemperatureRange(1), obj.TemperatureRange(2), ...
                    min(temperature), max(temperature));
                if obj.Extrapolation == "error"
                    error('patworks:adaptation:TemperatureOutOfRange', ...
                        '%s Set Extrapolation="warn" or "allow" to extrapolate.', detail);
                end
                warning('patworks:adaptation:TemperatureOutOfRange', ...
                    '%s The loading polynomials are extrapolated.', detail);
            end
            Y = patworks.adaptation.internal.lssApply(X, temperature, ...
                obj.Coefficients, obj.TemperatureCenter, obj.TemperatureScale, ...
                obj.EffectiveReferenceTemperature);
        end
    end
end

function temperature = temperatureVector(value, rowCount, name, expandScalar)
    if ~isnumeric(value) || ~isreal(value) || ~isvector(value) || any(~isfinite(value))
        error('patworks:adaptation:InvalidTemperature', ...
            'Metadata.%s must be a finite real numeric vector.', name);
    end
    temperature = double(value(:));
    if expandScalar && isscalar(temperature)
        temperature = repmat(temperature, rowCount, 1);
    end
    if numel(temperature) ~= rowCount
        error('patworks:adaptation:TemperatureSize', ...
            'Metadata.%s must hold one value per spectrum (%d), not %d.', ...
            name, rowCount, numel(temperature));
    end
end

function index = sampleGroups(ids, rowCount, name)
    if ischar(ids)
        ids = cellstr(ids);
    end
    if ~(isnumeric(ids) || isstring(ids) || iscategorical(ids) || iscellstr(ids)) || ...
            ~isvector(ids)
        error('patworks:adaptation:InvalidSampleIDs', ...
            ['Metadata.%s must be a numeric, string, categorical or cellstr vector ' ...
             'of sample labels.'], name);
    end
    if numel(ids) ~= rowCount
        error('patworks:adaptation:SampleIDsSize', ...
            'Metadata.%s must hold one label per designed spectrum (%d), not %d.', ...
            name, rowCount, numel(ids));
    end
    ids = ids(:);
    if any(ismissing(ids))
        error('patworks:adaptation:InvalidSampleIDs', ...
            'Metadata.%s must not contain missing labels.', name);
    end
    [~, ~, index] = unique(ids);
    index = index(:);
end

function [index, levels] = temperatureLevels(temperature, tolerance)
    % Sorted distinct temperatures; values within TOLERANCE of their sorted
    % neighbour share a level, placed at the mean of its rows.
    [sorted, order] = sort(temperature);
    starts = [true; diff(sorted) > tolerance];
    index = zeros(numel(temperature), 1);
    index(order) = cumsum(starts);
    levels = accumarray(index, temperature)./accumarray(index, 1);
    lowest = accumarray(index, temperature, [], @min);
    highest = accumarray(index, temperature, [], @max);
    exact = lowest == highest;
    levels(exact) = lowest(exact);
end
