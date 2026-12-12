classdef PlottingDiagnosticsReferenceTest < matlab.unittest.TestCase
    %PlottingDiagnosticsReferenceTest - Compare diagnostic plots with Agg data

    properties (TestParameter)
        diagnosticCase
    end
    methods (TestParameterDefinition, Static)
        function diagnosticCase = diagnosticCases()
            path = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','plotting_diagnostics_reference.json');
            if ~isfile(path)
                diagnosticCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(path));
            diagnosticCase = struct();
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.sourceCommit = fixture.metadata.sourceCommit;
                diagnosticCase.(entry.name) = entry;
            end
        end
    end
    methods (Test, TestTags = {'Reference','Graphics','Diagnostics'})
        function matchesRenderedSourceDiagnostic(testCase, diagnosticCase)
            testCase.assumeTrue(diagnosticCase.available, ...
                'Run tools/reference_plotting_diagnostics.py for fixtures.');
            testCase.verifyDiagnosticCase(diagnosticCase);
        end
    end
    methods (Access = private)
        function verifyDiagnosticCase(testCase, entry)
            testCase.verifyEqual(entry.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            inputs = cell(1,numel(entry.inputs));
            for index = 1:numel(inputs)
                inputs{index} = PlottingDiagnosticsReferenceTest.unpack(entry.inputs(index));
            end
            options = jsondecode(entry.optionsJson);
            if isfield(options,'Annotations')
                options.Annotations = string(options.Annotations);
            end
            if isfield(options,'ColorBy') && iscellstr(options.ColorBy)
                options.ColorBy = string(options.ColorBy);
            end
            optionArguments = namedargs2cell(options);
            constructor = str2func(['patworks.plotting.' entry.className]);
            plotObject = constructor(inputs{:},optionArguments{:});
            parsedRender = jsondecode(entry.renderOptionsJson);
            renderArguments = namedargs2cell(parsedRender);
            [figureHandle,axesHandle] = plotObject.show( ...
                'Visible','off',renderArguments{:});
            testCase.addTeardown(@() close(figureHandle));
            testCase.verifyEqual(string(figureHandle.Visible),"off");
            if isfield(parsedRender,'XLabel')
                testCase.verifyEqual(string(axesHandle.XLabel.String),string(entry.xLabel));
            else
                testCase.verifyGreaterThan(strlength(string(axesHandle.XLabel.String)),0);
            end
            if isfield(parsedRender,'YLabel')
                testCase.verifyEqual(string(axesHandle.YLabel.String),string(entry.yLabel));
            else
                testCase.verifyGreaterThan(strlength(string(axesHandle.YLabel.String)),0);
            end
            if isfield(parsedRender,'Title')
                testCase.verifyEqual(string(axesHandle.Title.String),string(entry.title));
            else
                testCase.verifyGreaterThan(strlength(string(axesHandle.Title.String)),0);
            end
            actual = plotObject.getData();
            fields = fieldnames(entry.data);
            for index = 1:numel(fields)
                name = fields{index};
                if entry.histogramOverride && any(strcmp(name,{'Edges','Counts'}))
                    continue
                end
                packed = entry.data.(name);
                if endsWith(entry.name,'boolean_false_band') && ...
                        any(strcmp(name,{'BandLower','BandUpper','NStd','ConfidenceLevel'}))
                    % Deliberate deviation since 0.19: AddConfidenceBand=false
                    % hides the band (the upstream source drew it for false).
                    testCase.verifyEmpty(actual.(name));
                    continue
                end
                if strcmp(entry.className,'QQPlot') && any(strcmp(name,{'BandLower','BandUpper'}))
                    % Deliberate deviation since 1.0: the band is the
                    % pointwise order-statistic band of Fox (2016), pinned
                    % against scipy in PlottingDiagnosticsTest, not the
                    % upstream line-fit band.
                    if isempty(PlottingDiagnosticsReferenceTest.unpack(packed))
                        testCase.verifyEmpty(actual.(name));
                    else
                        testCase.verifySize(actual.(name),size(actual.X));
                    end
                    continue
                end
                if strcmp(entry.className,'YResidualsPlot') && strcmp(name,'X') && ~isfield(options,'XValues')
                    expectedX = PlottingDiagnosticsReferenceTest.unpack(packed) + 1;
                    testCase.verifyEqual(double(actual.X),expectedX,AbsTol=2e-12,RelTol=2e-12);
                    continue
                end
                testCase.compare(actual.(name),packed);
            end
            if ~isempty(entry.annotationText)
                points = findobj(axesHandle,'Type','Text');
                actualText = string({points.String});
                testCase.verifyTrue(all(ismember(string(entry.annotationText),actualText)));
            end
            if ~isempty(entry.colorbarLabel)
                colorbars = findall(figureHandle,'Type','ColorBar');
                testCase.verifyEqual(string(colorbars(1).Label.String),string(entry.colorbarLabel));
            end
            if strcmp(entry.className,'ResidualDistributionPlot')
                histObj = findall(axesHandle,'Type','Histogram');
                testCase.verifyNotEmpty(histObj);
                testCase.compare(histObj(1).BinEdges(:),entry.data.Edges);
                testCase.compare(histObj(1).Values(:),entry.data.Counts);
            end
        end

        function compare(testCase, actual, packed)
            expected = PlottingDiagnosticsReferenceTest.unpack(packed);
            if isempty(expected)
                testCase.verifyEmpty(actual);
            else
                testCase.verifyEqual(size(actual),size(expected));
                testCase.verifyEqual(double(actual),expected,AbsTol=2e-12,RelTol=2e-12);
            end
        end
    end
    methods (Static, Access = private)
        function value = unpack(packed)
            shape = double(packed.shape(:).');
            if isempty(shape)
                shape = [1 1];
            elseif isscalar(shape)
                shape = [shape 1];
            end
            if packed.text
                values = string(packed.data);
            else
                values = double(packed.data);
                values(packed.nanIndices) = NaN;
                values(packed.positiveInfIndices) = Inf;
                values(packed.negativeInfIndices) = -Inf;
            end
            value = reshape(values,shape);
        end
    end
end
