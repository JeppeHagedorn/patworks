function result = applyTargetDetection(calibration,X,options)
    %applyTargetDetection - Score a new spectral image with a fitted target detector
    %   R = patworks.detection.applyTargetDetection(MODEL, X) scores the
    %   spectra or image X in one pass with the background basis, target
    %   library, score scales and limits fitted by iterativeTargetDetection;
    %   nothing is refitted. Use it to apply a detector calibrated on earlier
    %   scenes to a new acquisition; use iterativeTargetDetection to fit one.
    %
    %   Inputs:
    %       MODEL - the Model field of an iterativeTargetDetection result, or a
    %               complete (also earlier saved) result
    %       X     - pixels-by-bands matrix or height-by-width-by-bands cube on
    %               the same bands as the fit
    %
    %   Options:
    %       Axis, AxisUnits   - band coordinates and units; must equal those
    %                           given at fit (omit both if none were given)
    %       Mask              - logical pixel mask; excluded pixels keep their
    %                           rows, are labelled "excluded" and carry NaN
    %
    %   Result (struct): Classifications, PixelClass, Scores, Contributions,
    %   QResiduals, QLimit, ClutterMask, ImageSize, TargetNames, as in
    %   iterativeTargetDetection; DecisionMode is "calibrated".
    %
    %   Notes:
    %       A changed, shifted or reversed axis or different units are an
    %       error. Without a recorded axis only the band count is checked.
    %       Guide: docs/TARGET_DETECTION.md.
    %       XAxis= and XAxisUnits= are deprecated aliases of Axis= and
    %       AxisUnits= (warn once per session).
    %
    %   Example:
    %       rng(0); x = linspace(0, 1, 60);
    %       target = exp(-((x - 0.4)/0.05).^2);
    %       scene = @() reshape(1 + 0.3*x, 1, 1, []) .* (0.8 + 0.4*rand(20, 20)) + 0.002*randn(20, 20, 60);
    %       cube = scene();
    %       cube(5:8, 5:8, :) = cube(5:8, 5:8, :) + 0.3*reshape(target, 1, 1, []);
    %       fitted = patworks.detection.iterativeTargetDetection(cube, target, Axis=1000 + 10*(0:59), AxisUnits="nm");
    %       newCube = scene();
    %       r = patworks.detection.applyTargetDetection(fitted.Model, newCube, Axis=1000 + 10*(0:59), AxisUnits="nm");
    %       disp(groupcounts(r.PixelClass))
    %
    %   See also patworks.detection.iterativeTargetDetection,
    %   patworks.detection.scoreTargetTiles, patworks.plotting.plotTargetDetection
    arguments
        calibration (1,1) struct
        X {mustBeNumeric,mustBeNonempty,mustBeReal}
        options.Mask = []
        options.Axis = []
        options.XAxis   % deprecated alias of Axis
        options.AxisUnits (1,1) string = ""
        options.XAxisUnits (1,1) string   % deprecated alias of AxisUnits
    end
    options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.detection.applyTargetDetection", []);
    options = patworks.internal.deprecatedOption(options, "XAxisUnits", "AxisUnits", "patworks.detection.applyTargetDetection", "");
    model = readModel(calibration);
    [spectra,roi,imageSize] = patworks.detection.internal.itdSpectra(X,options.Mask);
    if size(spectra,2)~=size(model.Targets,2)
        error('patworks:detection:BandMismatch','X must have the same number of bands as the fitted library.');
    end
    [axis,units] = patworks.detection.internal.itdAxis(options.Axis,options.AxisUnits,size(spectra,2));
    if ~isequal(model.XAxis,axis) || ~isequal(model.XAxisUnits,units)
        error('patworks:detection:SpectralAxisMismatch','Supply the same ordered Axis and AxisUnits used for fitting.');
    end
    if any(roi)
        [C,residual] = patworks.detection.internal.itdContributions(spectra,model.Targets, ...
            model.ClutterBasis,model.WhiteningDirections,model.WhiteningFactors);
        q = sum(residual.^2,2);
    else
        C = zeros(0,numel(model.TargetNames));
        q = zeros(0,1);
    end
    fit = patworks.detection.internal.itdDecisions(model,C,q);
    result = patworks.detection.internal.itdResult(fit,roi,imageSize,model.TargetNames,fit.Possible,fit.NoCall);
    result.DecisionMode = "calibrated";
end

function model = readModel(calibration)
    model = calibration;
    if isfield(calibration,'Model')
        model = calibration.Model;
        if ~isstruct(model) || ~isscalar(model)
            error('patworks:detection:InvalidModel','Expected a scalar fitted ITD model.');
        end
        % Earlier fits kept the final limits and target names on the result.
        legacyFields = {'QLimit','LowThreshold','HighThreshold','TargetNames','XAxis','XAxisUnits'};
        if ~isfield(model,'FormatVersion') && ~any(isfield(model,legacyFields)) ...
                && all(isfield(calibration,{'QLimit','Settings','TargetNames'})) ...
                && isstruct(calibration.Settings) && all(isfield(calibration.Settings,{'LowThreshold','HighThreshold'}))
            model.QLimit = calibration.QLimit;
            model.LowThreshold = calibration.Settings.LowThreshold;
            model.HighThreshold = calibration.Settings.HighThreshold;
            model.TargetNames = calibration.TargetNames;
            model.FormatVersion = 1;
            model.XAxis = [];
            model.XAxisUnits = "";
        end
    end
    if ~isfield(model,'FormatVersion')
        error('patworks:detection:InvalidModel','Supply a versioned ITD Model or a complete earlier scene result with its decision limits.');
    elseif ~isequal(model.FormatVersion,1)
        error('patworks:detection:ModelVersion','This ITD model format version is unsupported.');
    end
    fields = {'Targets','ClutterBasis','WhiteningDirections','WhiteningFactors','ClutterMeanContribution', ...
        'ScoreScale','CoefficientResolution','LowThreshold','HighThreshold','QLimit','TargetNames','XAxis','XAxisUnits'};
    if ~all(isfield(model,fields))
        error('patworks:detection:InvalidModel','The ITD model is missing required geometry, limits or spectral metadata.');
    end
    [targetCount,bands] = size(model.Targets);
    directions = size(model.WhiteningDirections,2);
    if ~finiteMatrix(model.Targets) || isempty(model.Targets) || ...
            ~finiteMatrix(model.ClutterBasis) || size(model.ClutterBasis,1)~=bands || isempty(model.ClutterBasis) || ...
            ~finiteMatrix(model.WhiteningDirections) || size(model.WhiteningDirections,1)~=bands || ...
            ~finiteMatrix(model.WhiteningFactors) || ~isequal(size(model.WhiteningFactors),[directions 1]) || ...
            any(model.WhiteningFactors<=0)
        error('patworks:detection:InvalidModel','Invalid target, clutter or whitening dimensions or values.');
    end
    if ~finiteMatrix(model.ClutterMeanContribution) || ~isequal(size(model.ClutterMeanContribution),[1 targetCount]) || ...
            ~finiteMatrix(model.ScoreScale) || ~isequal(size(model.ScoreScale),[1 targetCount]) || any(model.ScoreScale<=0)
        error('patworks:detection:InvalidModel','Supply a finite mean and positive score scale per target.');
    end
    limits = {model.CoefficientResolution,model.QLimit,model.LowThreshold,model.HighThreshold};
    if ~all(cellfun(@(v)finiteMatrix(v) && isscalar(v) && v>=0,limits)) || ...
            model.LowThreshold==0 || model.HighThreshold<=model.LowThreshold
        error('patworks:detection:InvalidModel','Invalid numerical resolution or decision limits in the fitted model.');
    end
    names = model.TargetNames;
    if ~isstring(names) || ~isequal(size(names),[1 targetCount]) || ...
            any(ismissing(names) | strlength(strtrim(names))==0) || numel(unique(names))~=targetCount || ...
            ~isstring(model.XAxisUnits) || ~isscalar(model.XAxisUnits)
        error('patworks:detection:InvalidModel','Invalid target names or spectral units in the fitted model.');
    end
    [model.XAxis,model.XAxisUnits] = patworks.detection.internal.itdAxis(model.XAxis,model.XAxisUnits,bands);
end

function yes = finiteMatrix(value)
    yes = isa(value,'double') && ismatrix(value) && isreal(value) && ~issparse(value) && all(isfinite(value),'all');
end
