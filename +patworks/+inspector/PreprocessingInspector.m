classdef PreprocessingInspector < handle
    %PreprocessingInspector - Show the spectra after each step of a fitted pipeline
    %   INSPECTOR = patworks.inspector.PreprocessingInspector(PIPELINE, XCAL)
    %   keeps a fitted Pipeline and its calibration spectra; inspect(INSPECTOR)
    %   opens one figure of the raw spectra and one after each cumulative
    %   preprocessing step. Model steps (PCA, PLS, any step with predict) are
    %   left out, and nothing is refitted. Use it to check what each step does
    %   to your spectra; use patworks.plot.spectra for one figure of one state.
    %
    %   Inputs:
    %       PIPELINE - fitted patworks.Pipeline with at least one
    %                  preprocessing step
    %       XCAL     - numeric calibration spectra
    %       YCAL     - optional third input: values used to colour the spectra
    %
    %   Options:
    %       XTest, YTest - test spectra and their colour values
    %       XValidation, YValidation - validation spectra and their colour values
    %       Axis         - one coordinate or text label per raw variable
    %                      ([] = 1..p); text labels are kept as a string array
    %                      for getStepData and getPreprocessedXAxis (inspect
    %                      and inspectSpectra need numeric coordinates)
    %       Metadata     - metadata for metadata-dependent steps (struct());
    %                      XAxisUnits also names the plot axis ("nm":
    %                      Wavelength (nm), "cm^-1": Wavenumber (cm⁻¹)),
    %                      and ResponseNames and ResponseUnits (first
    %                      element) name the colour bar of ColorBy="y"
    %                      ("original extract (% Plato)")
    %       StepNames    - one name per pipeline step ([] = class names); a
    %                      last step that is a Pipeline ending in the model
    %                      counts by its own steps
    %   Options of inspect and inspectSpectra:
    %       ColorBy   - "y" (default), "sample_index", [] or a struct of
    %                   values per dataset
    %       ColorMode - "continuous" or "categorical" ("" = automatic)
    %       XLim      - x-axis limits ([] = full axis)
    %       FigSize   - [width height] in inches ([12 5])
    %       Visible   - "on" (default) or "off"
    %
    %   Methods (dataset names are "train", "test", "val"):
    %       inspect        - raw spectra and each cumulative step
    %       inspectSpectra - raw and fully preprocessed spectra only
    %       getStepData    - struct per state: Name, X, XAxis, Metadata
    %       getPreprocessedData, getPreprocessedXAxis, summary, closeFigures
    %
    %   Properties: Pipeline, PreprocessingSteps (Name, Transformer),
    %   Transformer (fitted prefix), Datasets, NumFeaturesIn, NumSamples,
    %   Axis, Metadata, StepNames.
    %
    %   Notes:
    %       After a step that changes the number of variables in another way
    %       than selecting them, the axis falls back to the indices
    %       1..width. The inspector is a handle object; closeFigures closes
    %       its figures.
    %       Guide: docs/PREPROCESSING.md.
    %       XAxis= is a deprecated alias of Axis= (warns once per session);
    %       the XAxis property reads Axis.
    %
    %   Example:
    %       d = patworks.datasets.load("beer");
    %       cal = d.role("calibration");
    %       recipe = patworks.Pipeline({patworks.preprocessing.SNV(), patworks.preprocessing.SavGol(Window=11, PolyOrder=2), patworks.regression.PLS(NumComponents=4)});
    %       model = fit(recipe, cal);
    %       inspector = patworks.inspector.PreprocessingInspector(model, cal.X, cal.Y, Axis=d.Axis);
    %       figures = inspect(inspector, Visible="off");
    %       disp(string(fieldnames(figures)).')
    %       closeFigures(inspector);
    %
    %   See also patworks.plot.spectra, patworks.inspector.PCAInspector,
    %   patworks.inspector.PLSInspector, patworks.Pipeline

    properties (SetAccess = private)
        Pipeline % Fitted pipeline value (a nested final model by its own steps)
        PreprocessingSteps % Struct array with Name and Transformer fields
        Datasets % Datasets keyed by train, test, and val
        NumFeaturesIn = 0 % Number of raw variables
        Axis = [] % Display coordinates for raw spectra
        FeatureNames = [] % Explicit display axis, or empty
        Metadata = struct() % Metadata passed through fitted preprocessing
        StepNames = strings(1,0) % Original pipeline step names
    end

    properties (Dependent, SetAccess = private)
        Model % Alias for Pipeline
        Transformer % Fitted preprocessing prefix
        NumFeatures % Alias for NumFeaturesIn
        NumSamples % Sample counts keyed by dataset
    end

    properties (Access = private)
        TrackedFigures = gobjects(0) % Figures owned by this inspector
        PreprocessedCache = struct() % Cached cumulative spectra
        PreprocessingIndices = [] % Original preprocessing positions
    end

    methods
        function obj = PreprocessingInspector(pipeline,Xtrain,ytrain,options)
            arguments
                pipeline (1,1) {mustBeA(pipeline,'patworks.Pipeline')}
                Xtrain {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonempty}
                ytrain = []
                options.XTest = []
                options.YTest = []
                options.XValidation = []
                options.YValidation = []
                options.Axis = []
                options.XAxis   % deprecated alias of Axis
                options.Metadata (1,1) {mustBeA(options.Metadata,'struct')} = struct()
                options.StepNames = []
            end
            options = patworks.internal.deprecatedOption(options, "XAxis", "Axis", "patworks.inspector.PreprocessingInspector", []);
            if ~pipeline.IsFitted
                error('patworks:inspector:PipelineNotFitted', ...
                    'Fit the pipeline before constructing an inspector.');
            end
            [flat,final] = patworks.internal.unnestModel(pipeline);
            if patworks.inspector.PreprocessingInspector.isModelStep(final)
                % A last step that is a Pipeline ending in the model: the
                % steps before that model are preprocessing.
                pipeline = flat;
            end
            obj.Pipeline = pipeline;
            obj.StepNames = patworks.inspector.PreprocessingInspector.resolveStepNames( ...
                pipeline.Steps,options.StepNames);
            preprocessing = struct('Name',{},'Transformer',{});
            for index = 1:numel(pipeline.Steps)
                step = pipeline.Steps{index};
                if ~patworks.inspector.PreprocessingInspector.isModelStep(step)
                    preprocessing(end+1) = struct( ...
                        'Name',obj.StepNames(index),'Transformer',step); %#ok<AGROW>
                    obj.PreprocessingIndices(end+1) = index;
                    if isa(step,'patworks.Pipeline')
                        warning('patworks:inspector:OpaquePipeline', ...
                            'Nested pipeline step %s is shown as one step.', ...
                            obj.StepNames(index));
                    end
                end
            end
            if isempty(preprocessing)
                error('patworks:inspector:NoPreprocessingSteps', ...
                    'The pipeline contains no preprocessing steps to inspect.');
            end
            obj.PreprocessingSteps = preprocessing;
            Xtrain = patworks.internal.matrix(Xtrain);
            obj.NumFeaturesIn = size(Xtrain,2);
            obj.Datasets = struct('train',patworks.inspector.PreprocessingInspector.dataset( ...
                Xtrain,ytrain,obj.NumFeaturesIn));
            if ~isempty(options.XTest)
                obj.Datasets.test = patworks.inspector.PreprocessingInspector.dataset( ...
                    options.XTest,options.YTest,obj.NumFeaturesIn);
            end
            if ~isempty(options.XValidation)
                obj.Datasets.val = patworks.inspector.PreprocessingInspector.dataset( ...
                    options.XValidation,options.YValidation,obj.NumFeaturesIn);
            end
            obj.Metadata = options.Metadata;
            if isempty(options.Axis)
                obj.Axis = 1:obj.NumFeaturesIn;
            else
                if ~(isnumeric(options.Axis) || isstring(options.Axis) || ...
                        iscellstr(options.Axis) || iscategorical(options.Axis))
                    error('patworks:inspector:AxisType', ...
                        ['Axis must be numeric or text labels (a string array or a cell array ' ...
                        'of character vectors), one per raw variable.']);
                end
                if ~isvector(options.Axis) || numel(options.Axis) ~= obj.NumFeaturesIn
                    error('patworks:inspector:AxisSize', ...
                        'Axis must contain one coordinate per raw variable.');
                end
                if ~isnumeric(options.Axis)
                    % A string array: a cell array in a struct() call would
                    % make one struct per label.
                    options.Axis = string(options.Axis);
                end
                obj.FeatureNames = reshape(options.Axis,1,[]);
                obj.Axis = obj.FeatureNames;
                if isnumeric(obj.Axis) && ~isfield(obj.Metadata,'XAxis')
                    obj.Metadata.XAxis = obj.Axis;
                end
            end
        end

        function model = get.Model(obj)
            model = obj.Pipeline;
        end

        function transformer = get.Transformer(obj)
            transformer = patworks.Pipeline.fromFittedSteps( ...
                {obj.PreprocessingSteps.Transformer});
        end

        function count = get.NumFeatures(obj)
            count = obj.NumFeaturesIn;
        end

        function counts = get.NumSamples(obj)
            names = fieldnames(obj.Datasets);
            counts = struct();
            for index = 1:numel(names)
                counts.(names{index}) = size(obj.Datasets.(names{index}).X,1);
            end
        end

        function data = getStepData(obj,dataset)
            %getStepData - Return raw and cumulative preprocessed spectra
            %   S = getStepData(OBJ,DATASET) returns one struct per step,
            %   beginning with raw data. S contains Name, X, XAxis, and
            %   Metadata. Fitted transformations are applied once each.
            %
            %   See also getPreprocessedData, inspect
            arguments
                obj (1,1) patworks.inspector.PreprocessingInspector
                dataset {mustBeTextScalar} = "train"
            end
            name = char(dataset);
            ds = obj.getDataset(name);
            if isfield(obj.PreprocessedCache,name)
                data = obj.PreprocessedCache.(name);
                return
            end
            X = ds.X;
            metadata = obj.Metadata;
            data = struct('Name',"raw",'X',X,'XAxis',{obj.Axis}, ...
                'Metadata',metadata);
            for index = 1:numel(obj.PreprocessingSteps)
                step = obj.PreprocessingSteps(index).Transformer;
                X = step.transform(X,Metadata=metadata);
                metadata = step.transformMetadata(metadata);
                axis = obj.resolveAxis(index,size(X,2),metadata);
                key = "step_"+index+"_"+obj.PreprocessingSteps(index).Name;
                data(end+1) = struct('Name',key,'X',X,'XAxis',{axis}, ...
                    'Metadata',metadata); %#ok<AGROW>
            end
            obj.PreprocessedCache.(name) = data;
        end

        function X = getPreprocessedData(obj,dataset)
            %getPreprocessedData - Apply the complete fitted preprocessing
            %   X = getPreprocessedData(OBJ,DATASET) returns the fully
            %   preprocessed train, test, or val matrix.
            %
            %   See also getStepData, getPreprocessedXAxis
            arguments
                obj (1,1) patworks.inspector.PreprocessingInspector
                dataset {mustBeTextScalar} = "train"
            end
            data = obj.getStepData(dataset);
            X = data(end).X;
        end

        function axis = getPreprocessedXAxis(obj)
            %getPreprocessedXAxis - Return the final spectra display axis
            %   A = getPreprocessedXAxis(OBJ) composes fitted selector
            %   masks on an explicit axis. Other changes in width fall back
            %   to 1-based feature coordinates (1..width).
            %   Composite steps propagate physical axes and explicit text
            %   labels; mixed latent blocks use 1-based coordinates.
            %
            %   See also getStepData, inspectSpectra
            data = obj.getStepData("train");
            axis = data(end).XAxis;
        end

        function result = summary(obj)
            %SUMMARY - Return preprocessing and dataset information
            %   S = SUMMARY(OBJ) returns a scalar struct describing every
            %   included preprocessing step and excluded model step.
            %
            %   See also inspect, disp
            steps = struct('Step',{},'Name',{},'Type',{});
            excluded = struct('Name',{},'Type',{});
            for index = 1:numel(obj.PreprocessingSteps)
                steps(end+1) = struct('Step',index, ...
                    'Name',obj.PreprocessingSteps(index).Name, ...
                    'Type',patworks.inspector.PreprocessingInspector.shortClass( ...
                    obj.PreprocessingSteps(index).Transformer)); %#ok<AGROW>
            end
            for index = 1:numel(obj.Pipeline.Steps)
                if patworks.inspector.PreprocessingInspector.isModelStep(obj.Pipeline.Steps{index})
                    excluded(end+1) = struct('Name',obj.StepNames(index), ...
                        'Type',patworks.inspector.PreprocessingInspector.shortClass( ...
                        obj.Pipeline.Steps{index})); %#ok<AGROW>
                end
            end
            result = struct('PipelineType',"Pipeline", ...
                'TotalSteps',numel(obj.Pipeline.Steps), ...
                'NumPreprocessingSteps',numel(steps), ...
                'NumExcludedSteps',numel(excluded), ...
                'NumFeatures',obj.NumFeaturesIn,'NumSamples',obj.NumSamples, ...
                'Steps',steps,'Excluded',excluded);
        end

        function figures = inspect(obj,dataset,options)
            %INSPECT - Plot the cumulative effect of every fitted step
            %   F = INSPECT(OBJ,DATASET) returns a struct of figures for
            %   raw spectra and each cumulative preprocessing step.
            %
            %   F = INSPECT(OBJ,["train","test"],Visible="off") overlays
            %   datasets. ColorBy="y", "sample_index", a dataset struct,
            %   or empty controls colors for a single dataset.
            %
            %   See also inspectSpectra, closeFigures
            arguments
                obj (1,1) patworks.inspector.PreprocessingInspector
                dataset = "train"
                options.ColorBy = "y"
                options.XLim = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite} = [12 5]
                options.ColorMode = ""
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            names = obj.normalizeDatasets(dataset);
            obj.closeFigures();
            data = cell(1,numel(names));
            for index = 1:numel(names)
                data{index} = obj.getStepData(names(index));
            end
            figures = struct();
            for index = 1:numel(data{1})
                states = cellfun(@(value) value(index),data,'UniformOutput',false);
                if index == 1
                    titleText = "Raw Spectra";
                else
                    titleText = "Step "+(index-1)+": after "+ ...
                        patworks.inspector.PreprocessingInspector.shortClass( ...
                        obj.PreprocessingSteps(index-1).Transformer);
                end
                fig = obj.plotStates(states,names,titleText,options);
                key = matlab.lang.makeValidName(char(states{1}.Name));
                figures.(key) = fig;
            end
            obj.trackFigures(figures);
        end

        function figures = inspectSpectra(obj,dataset,options)
            %inspectSpectra - Plot raw and fully preprocessed spectra
            %   F = inspectSpectra(OBJ,DATASET) returns raw_spectra and
            %   preprocessed_spectra figures. Multiple datasets are overlaid.
            %
            %   F = inspectSpectra(...,ColorBy=C,XLim=L,Visible="off")
            %   controls coloring, visible coordinates, and figure visibility.
            %
            %   See also inspect, closeFigures
            arguments
                obj (1,1) patworks.inspector.PreprocessingInspector
                dataset = "train"
                options.ColorBy = "y"
                options.XLim = []
                options.FigSize {mustBeNumeric,mustBeReal,mustBeFinite} = [12 5]
                options.ColorMode = ""
                options.Visible {patworks.internal.mustBeOnOff} = "on"
            end
            options.Visible = patworks.internal.onOff(options.Visible);
            names = obj.normalizeDatasets(dataset);
            raw = cell(1,numel(names));
            final = cell(1,numel(names));
            for index = 1:numel(names)
                states = obj.getStepData(names(index));
                raw{index} = states(1);
                final{index} = states(end);
            end
            rawTitle = "Raw Spectra";
            processedTitle = "Preprocessed Spectra";
            if numel(names) > 1
                rawTitle = rawTitle+" Comparison";
                processedTitle = processedTitle+" Comparison";
            end
            figures.raw_spectra = obj.plotStates(raw,names,rawTitle,options);
            figures.preprocessed_spectra = obj.plotStates( ...
                final,names,processedTitle,options);
            obj.trackFigures(figures);
        end

        function closeFigures(obj)
            %closeFigures - Close figures created by this inspector
            %   closeFigures(OBJ) closes all still-valid owned figures.
            %
            %   See also inspect, inspectSpectra
            valid = isgraphics(obj.TrackedFigures,'figure');
            if any(valid)
                close(obj.TrackedFigures(valid));
            end
            obj.TrackedFigures = gobjects(0);
        end

        function disp(obj)
            fprintf('  PreprocessingInspector: %d steps, %d features\n', ...
                numel(obj.PreprocessingSteps),obj.NumFeaturesIn);
            disp(obj.NumSamples);
        end
    end

    methods (Access = private)
        function ds = getDataset(obj,name)
            if ~isfield(obj.Datasets,name)
                if ismember(string(name),["test","val"])
                    error('patworks:inspector:MissingDataset', ...
                        'Dataset %s was not supplied to the constructor.',name);
                end
                error('patworks:inspector:InvalidDataset', ...
                    'Unknown dataset %s; choose train, test, or val.',name);
            end
            ds = obj.Datasets.(name);
        end

        function names = normalizeDatasets(obj,input)
            if ~(ischar(input) || isstring(input) || iscellstr(input))
                error('patworks:inspector:InvalidDataset', ...
                    'Dataset must be a name or vector of names.');
            end
            names = reshape(string(input),1,[]);
            if isempty(names)
                error('patworks:inspector:InvalidDataset','Choose a dataset.');
            end
            for index = 1:numel(names)
                obj.getDataset(char(names(index)));
            end
        end

        function axis = resolveAxis(obj,numSteps,width,metadata)
            steps = {obj.PreprocessingSteps(1:numSteps).Transformer};
            if containsComposite(steps)
                hasTextLabels = ~isempty(obj.FeatureNames) && ...
                    ~isnumeric(obj.FeatureNames);
                if hasTextLabels
                    metadata = obj.Metadata;
                    metadata.FeatureNames = reshape(string(obj.FeatureNames),1,[]);
                    for index=1:numSteps
                        metadata = steps{index}.transformMetadata(metadata);
                    end
                end
                if isfield(metadata,'XAxis') && isvector(metadata.XAxis) && ...
                        numel(metadata.XAxis)==width
                    axis = reshape(metadata.XAxis,1,[]);
                elseif hasTextLabels && isfield(metadata,'FeatureNames') && ...
                        isvector(metadata.FeatureNames) && numel(metadata.FeatureNames)==width
                    axis = reshape(metadata.FeatureNames,1,[]);
                else
                    axis = 1:width;
                end
                return
            end
            if isempty(obj.FeatureNames)
                axis = 1:width;
                return
            end
            axis = obj.FeatureNames;
            for index = 1:numSteps
                step = obj.PreprocessingSteps(index).Transformer;
                if ismethod(step,'getSupport')
                    support = step.getSupport();
                    if numel(support) ~= numel(axis)
                        % A step before this selector changed the width:
                        % the names no longer line up with the mask.
                        axis = 1:width;
                        return
                    end
                    axis = axis(support);
                end
            end
            if numel(axis) ~= width
                axis = 1:width;
            end
        end

        function text = axisLabelText(obj)
            % Name the axis from its units (Metadata.XAxisUnits); never
            % guess wavenumbers for an axis without units.
            if isempty(obj.FeatureNames)
                text = "Feature Index";
                return
            end
            text = "";
            if isfield(obj.Metadata,'XAxisUnits')
                text = patworks.inspector.internal.spectralAxisLabel(obj.Metadata.XAxisUnits);
            end
            if text == ""
                text = "Axis value";
            end
        end

        function fig = plotStates(obj,states,names,titleText,options)
            xlabelText = obj.axisLabelText();
            if numel(names) == 1
                ds = obj.getDataset(char(names(1)));
                color = obj.colorValues(options.ColorBy,names(1),ds);
                labels = [];
                if isempty(color)
                    labels = repmat("",size(ds.X,1),1);
                end
                chart = patworks.plotting.SpectraPlot( ...
                    states{1}.XAxis,states{1}.X,ColorBy=color,Labels=labels, ...
                    ColorMode=options.ColorMode,ColorbarLabel=obj.colorbarText(options.ColorBy));
                datasetLabel = char(names(1));
                datasetLabel(1) = upper(datasetLabel(1));
                [fig,~] = chart.show(Visible=options.Visible, ...
                    Title=titleText+" ("+string(datasetLabel)+")", ...
                    XLabel=xlabelText,YLabel="Intensity", ...
                    XLim=options.XLim,FigSize=options.FigSize);
            else
                fig = figure('DefaultAxesColorOrder',patworks.plotting.internal.colorMap('tab10'), ...
                    'Colormap',patworks.plotting.internal.colorMap('viridis'), ...
                    'Visible',char(options.Visible));
                patworks.plotting.internal.lightFigure(fig);
                fig.Units = 'inches';
                fig.Position(3:4) = options.FigSize;
                ax = axes(fig);
                hold(ax,'on');
                colors = patworks.plotting.Style.DatasetColors;
                for index = 1:numel(names)
                    labels = repmat("",size(states{index}.X,1),1);
                    datasetLabel = char(names(index));
                    datasetLabel(1) = upper(datasetLabel(1));
                    labels(1) = string(datasetLabel);
                    chart = patworks.plotting.SpectraPlot( ...
                        states{index}.XAxis,states{index}.X,Labels=labels, ...
                        ColorMode=options.ColorMode);
                    chart.render(ax,Color=colors.(names(index)), ...
                        Alpha=0.6,LineWidth=1);
                end
                title(ax,titleText,'FontWeight','bold');
                xlabel(ax,xlabelText);
                ylabel(ax,'Intensity');
                grid(ax,'on');
                if ~isempty(options.XLim)
                    xlim(ax,options.XLim);
                end
                patworks.plotting.internal.enableInteractiveLegend(ax);
            end
        end

        function values = colorValues(~,specification,name,ds)
            values = [];
            if ischar(specification) || isstring(specification)
                if string(specification) == "y" && ~isempty(ds.Y)
                    values = ds.Y(:,1);
                elseif string(specification) == "sample_index"
                    values = (1:size(ds.X,1)).';
                end
            elseif isstruct(specification) && isfield(specification,name)
                supplied = specification.(name);
                values = supplied(:,1);
            end
        end

        function text = colorbarText(obj,specification)
            % What the colours show: the response (Metadata.ResponseNames
            % and ResponseUnits, first element), the row, or a value the
            % inspector knows nothing about.
            text = "Reference Value";
            if ~(ischar(specification) || isstring(specification))
                return
            end
            if string(specification) == "sample_index"
                text = "Sample index";
            elseif string(specification) == "y"
                name = firstText(obj.Metadata,'ResponseNames');
                unit = firstText(obj.Metadata,'ResponseUnits');
                if name ~= ""
                    text = name;
                end
                if unit ~= "" && ~contains(text,"("+unit+")")   % as SpectralData.responseLabel
                    text = text+" ("+unit+")";
                end
            end
        end

        function trackFigures(obj,figures)
            names = fieldnames(figures);
            for index = 1:numel(names)
                obj.TrackedFigures(end+1) = figures.(names{index});
            end
        end
    end

    methods (Static, Access = private)
        function result = isModelStep(step)
            cls = string(class(step));
            result = startsWith(cls,'patworks.decomposition.') || ...
                startsWith(cls,'patworks.multiway.') || ...
                isa(step,'patworks.regression.PLS') || ...
                (~isa(step,'patworks.Pipeline') && ismethod(step,'predict'));
        end

        function name = shortClass(value)
            parts = split(string(class(value)),'.');
            name = parts(end);
        end

        function names = resolveStepNames(steps,supplied)
            if isempty(supplied)
                names = strings(1,numel(steps));
                for index = 1:numel(steps)
                    names(index) = lower(patworks.inspector.PreprocessingInspector.shortClass(steps{index}));
                end
                original = names;
                for index = 1:numel(names)
                    locations = find(original == original(index));
                    if numel(locations) > 1
                        names(index) = original(index)+"_"+find(locations == index);
                    end
                end
            else
                if ~(ischar(supplied) || isstring(supplied) || iscellstr(supplied))
                    error('patworks:inspector:StepNames', ...
                        'StepNames must contain text labels.');
                end
                names = reshape(string(supplied),1,[]);
                if numel(names) ~= numel(steps) || any(ismissing(names)) || ...
                        any(strlength(names) == 0) || numel(unique(names)) ~= numel(names)
                    error('patworks:inspector:StepNames', ...
                        'Supply one unique nonempty name per pipeline step.');
                end
            end
        end

        function ds = dataset(X,y,width)
            X = patworks.internal.matrix(X);
            if size(X,2) ~= width
                error('patworks:inspector:FeatureMismatch', ...
                    'All datasets must have the same raw variable count.');
            end
            if ~isempty(y)
                if isvector(y)
                    y = y(:);
                end
                if ~ismatrix(y) || size(y,1) ~= size(X,1)
                    error('patworks:inspector:TargetSize', ...
                        'Responses must have one row per sample.');
                end
                if isnumeric(y) || islogical(y)
                    mustBeReal(y);
                    mustBeFinite(y);
                elseif ~(isstring(y) || iscellstr(y) || iscategorical(y))
                    error('patworks:inspector:TargetType', ...
                        'Responses must be numeric or text labels.');
                end
            end
            ds = struct('X',X,'Y',{y},'Labels',[],'NumSamples',size(X,1));   % {}: cellstr labels
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        XAxis % deprecated: use Axis
    end

    methods
        function value = get.XAxis(obj)
            value = obj.Axis;
        end

        function set.XAxis(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Axis = value;
        end
    end
end

function found = containsComposite(steps)
    %containsComposite - Identify direct or nested feature-branch prefixes
    found = false;
    for index=1:numel(steps)
        step = steps{index};
        if isa(step,'patworks.compose.ColumnTransformer') || ...
                isa(step,'patworks.Pipeline') && containsComposite(step.Steps)
            found = true;
            return
        end
    end
end

function text = firstText(metadata,field)
    %firstText - First element of a text field, "" when absent or missing
    text = "";
    if isfield(metadata,field) && ~isempty(metadata.(field))
        values = string(metadata.(field));
        if ~ismissing(values(1))
            text = values(1);
        end
    end
end
