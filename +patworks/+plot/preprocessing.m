function h = preprocessing(pipeline, data, options)
    %preprocessing - Plot the spectra before and after each preprocessing step
    %   H = patworks.plot.preprocessing(PIPE,D) answers "what does each
    %   preprocessing step do?". It draws the raw spectra of D, then the
    %   spectra after each fitted step of PIPE (via transformThrough), one
    %   figure per stage. H is a patworks.plot.Plot array with one element
    %   per stage; the subtitle names the step.
    %
    %   A final model step (PLS, PCA or anything with predict or XScores)
    %   is not drawn: its output is not spectral. A last step that is itself
    %   a Pipeline counts by its own steps.
    %
    %   Options:
    %       Steps    - stages to draw: 0 = raw, k = after step k
    %                  (default: all, 0:numel(preprocessing steps))
    %       ColorBy  - response name, Samples column, "role" or a vector
    %       Exclude  - N-by-2 axis ranges to shade
    %       Title, Subtitle - override the automatic texts (all stages)
    %       Parent   - existing axes; only valid with one stage (Steps=k)
    %       Visible  - "on" (default) or "off"
    %
    %   H(k).Data has one row per spectrum; H(k).Info adds Stage,
    %   NumStages, StepName and StepClass.
    %
    %   Example:
    %       d = patworks.datasets.load("tablets");
    %       cal = d.role("calibration");
    %       pipe = fit(patworks.Pipeline({patworks.preprocessing.SavGol(Window=15, PolyOrder=2, ...
    %           Derivative=1), patworks.preprocessing.SNV(), ...
    %           patworks.preprocessing.MeanCenter(), patworks.regression.PLS(NumComponents=5)}), cal);
    %       patworks.plot.preprocessing(pipe, cal, ColorBy="API");
    %       patworks.plot.preprocessing(pipe, cal, Steps=2);   % after SNV only
    %
    %   See also patworks.plot.spectra, patworks.Pipeline/transformThrough
    arguments
        pipeline (1,1) patworks.Pipeline
        data
        options.Steps double {mustBeInteger, mustBeNonnegative} = []
        options.ColorBy = []
        options.Exclude (:,2) double = zeros(0, 2)
        options.Title (1,1) string = missing
        options.Subtitle (1,1) string = missing
        options.Parent = []
        options.Visible {patworks.internal.mustBeOnOff} = "on"
    end
    options.Visible = patworks.internal.onOff(options.Visible);
    if ~pipeline.IsFitted
        error('patworks:plot:NotFitted', 'Fit the pipeline first and keep the returned value.');
    end
    d = patworks.plot.internal.asData(data);
    pipeline = patworks.internal.unnestModel(pipeline);   % the stages before a nested final model too
    steps = pipeline.Steps;
    last = numel(steps);
    final = steps{end};
    if ismethod(final, 'predict') || isprop(final, 'XScores')
        last = last - 1;
    end
    stages = reshape(options.Steps, 1, []);
    if isempty(stages)
        stages = 0:last;
    end
    if any(stages > last)
        error('patworks:plot:Steps', ...
            'Steps must lie in 0:%d (0 = raw, k = after preprocessing step k).', last);
    end
    if ~isempty(options.Parent) && numel(stages) ~= 1
        error('patworks:plot:Parent', ...
            'Parent is only valid when one stage is drawn; choose it with Steps=k.');
    end

    names = strings(1, last);
    for k = 1:last
        names(k) = patworks.plot.internal.stepName(steps{k});
    end
    dataText = patworks.plot.internal.describeData(d);

    h = patworks.plot.Plot.empty(1, 0);
    for stage = stages
        if stage == 0
            dk = d;
            titleText = "Raw spectra";
            stepText = "Before preprocessing";
            stepName = "Raw";
            stepClass = "";
            yText = string(missing);
        else
            [Xk, metadata] = pipeline.transformThrough(d, stage);
            dk = stageData(d, Xk, metadata);
            titleText = "Preprocessed spectra";
            stepText = sprintf("Step %d of %d: %s", stage, last, names(stage));
            if stage > 1
                stepText = stepText + " (after " + strjoin(names(1:stage-1), " + ") + ")";
            end
            stepName = names(stage);
            stepClass = string(class(steps{stage}));
            yText = "Preprocessed signal";   % no unit is claimed for transformed data
        end
        if ~ismissing(options.Title)
            titleText = options.Title;
        end
        subtitleText = options.Subtitle;
        if ismissing(subtitleText)
            subtitleText = stepText + "  ·  " + dataText;
        end
        s = patworks.plot.spectra(dk, ColorBy=options.ColorBy, Exclude=options.Exclude, ...
            YLabel=yText, Title=titleText, Subtitle=subtitleText, ...
            Parent=options.Parent, Visible=options.Visible);
        info = s.Info;
        info.Stage = stage;
        info.NumStages = last;
        info.StepName = stepName;
        info.StepClass = stepClass;
        h(end+1) = patworks.plot.Plot(s.Figure, s.Axes, s.Graphics, s.Data, info, ...
            s.OwnsFigure); %#ok<AGROW>
    end
end

function dk = stageData(d, Xk, metadata)
    % Keep the spectral axis when the step preserved or subset it;
    % otherwise fall back to variable indices.
    p = size(Xk, 2);
    axis = [];
    if isfield(metadata, 'XAxis') && numel(metadata.XAxis) == p
        axis = double(reshape(metadata.XAxis, 1, []));
    elseif p == d.NumVariables
        axis = d.Axis;
    end
    if ~isempty(axis)
        dk = d.withX(Xk, axis);
    else
        dk = patworks.SpectralData(Xk, Axis=1:p, AxisName="Variable", Y=d.Y, ...
            ResponseNames=d.ResponseNames, ResponseUnits=d.ResponseUnits, ...
            Samples=d.Samples, Name=d.Name, Info=d.Info);
    end
end
