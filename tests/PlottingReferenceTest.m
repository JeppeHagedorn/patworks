classdef PlottingReferenceTest < matlab.unittest.TestCase
    %PlottingReferenceTest - Match plot data and labels from Matplotlib Agg
    properties (TestParameter)
        plotCase
    end
    methods (TestParameterDefinition, Static)
        function plotCase = plotCases()
            path = fullfile(fileparts(mfilename('fullpath')), ...
                'fixtures','plotting_reference.json');
            if ~isfile(path)
                plotCase = struct('fixtureMissing',struct('available',false));
                return
            end
            fixture = jsondecode(fileread(path));
            plotCase = struct;
            for index = 1:numel(fixture.cases)
                entry = fixture.cases(index);
                entry.available = true;
                entry.sourceCommit = fixture.metadata.sourceCommit;
                plotCase.(entry.name) = entry;
            end
        end
    end
    methods (Test, TestTags={'Reference','Graphics'})
        function matchesSourcePlotSemantics(testCase,plotCase)
            testCase.assumeTrue(plotCase.available, ...
                'Run tools/reference_plotting.py to generate graphics fixtures.');
            testCase.verifyCase(plotCase);
        end
    end
    methods (Access=private)
        function verifyCase(testCase,entry)
            testCase.verifyEqual(entry.sourceCommit, ...
                'd6e26c5bd5e652722e74d242021f8b327de34599');
            inputs = cell(1,numel(entry.inputs));
            for index = 1:numel(inputs)
                inputs{index} = PlottingReferenceTest.unpack(entry.inputs(index));
            end
            constructor = str2func("patworks.plotting."+entry.className);
            parsedOpts = jsondecode(entry.optionsJson);
            args = namedargs2cell(parsedOpts);
            obj = constructor(inputs{:},args{:});
            parsedRenderOpts = jsondecode(entry.renderOptionsJson);
            renderArgs = namedargs2cell(parsedRenderOpts);
            [fig,ax] = obj.show('Visible','off',renderArgs{:});
            testCase.addTeardown(@() close(fig));
            testCase.verifyEqual(string(fig.Visible),"off");
            if isfield(parsedRenderOpts,'XLabel')
                testCase.verifyEqual(string(ax.XLabel.String),string(entry.xLabel));
            else
                testCase.verifyGreaterThan(strlength(string(ax.XLabel.String)),0);
            end
            if isfield(parsedRenderOpts,'YLabel')
                testCase.verifyEqual(string(ax.YLabel.String),string(entry.yLabel));
            else
                testCase.verifyGreaterThan(strlength(string(ax.YLabel.String)),0);
            end
            if isfield(parsedRenderOpts,'Title')
                testCase.verifyEqual(string(ax.Title.String),string(entry.title));
            end
            actual = obj.getData();
            fields = fieldnames(entry.data);
            for index = 1:numel(fields)
                name = fields{index};
                if name=="Labels" && ismember(string(entry.className),["SpectraPlot","FeatureSelectionPlot"]) && ~isfield(parsedOpts,'Labels')
                    expectedLabels = "Spectrum "+string(1:size(actual.Y,1));
                    testCase.verifyEqual(string(actual.Labels(:)),expectedLabels(:));
                    continue
                end
                expectedVal = double(PlottingReferenceTest.unpack(entry.data.(name)));
                if name=="X" && ( ...
                        (entry.className=="DistancesPlot" && ~isfield(parsedOpts,'X')) || ...
                        (entry.className=="LoadingsPlot" && (~isfield(parsedOpts,'FeatureNames') || ~isnumeric(parsedOpts.FeatureNames))))
                    expectedVal = expectedVal + 1;
                end
                testCase.verifyEqual(double(actual.(name)),expectedVal, ...
                    AbsTol=1e-12,RelTol=1e-12);
            end
            expectedLegend = string(entry.legend(:));
            if ismember(string(entry.className),["SpectraPlot","FeatureSelectionPlot"]) && ...
                    ~isfield(parsedOpts,'Labels') && ~isfield(parsedOpts,'ColorBy')
                expectedLegend = regexprep(expectedLegend,'^Spectrum (\d+)$', ...
                    'Spectrum ${num2str(str2double($1)+1)}');
            elseif entry.className=="ScoresPlot" && isfield(parsedOpts,'ConfidenceEllipse') && ...
                    ~isempty(parsedOpts.ConfidenceEllipse) && ~isequal(parsedOpts.ConfidenceEllipse,false)
                % PATworks now labels the confidence ellipse in the legend.
                if ~isempty(ax.Legend) && isgraphics(ax.Legend)
                    actualLegend = string(ax.Legend.String(:));
                    testCase.verifyTrue(all(ismember(expectedLegend,actualLegend)));
                end
                expectedLegend = [];
            end
            if ~isempty(expectedLegend)
                actualLegend = strings(0,1);
                if ~isempty(ax.Legend) && isgraphics(ax.Legend)
                    actualLegend = string(ax.Legend.String(:));
                end
                testCase.verifyEqual(actualLegend,expectedLegend);
            end
            if ~isempty(entry.ellipses)
                patches = findall(ax,'Type','patch','Tag','PATworksConfidenceEllipse');
                geometry = patches(1).UserData;
                testCase.verifyEqual(geometry.Center, ...
                    PlottingReferenceTest.unpack(entry.ellipses.center).',AbsTol=1e-12);
                testCase.verifyEqual(geometry.Width,entry.ellipses.width,AbsTol=1e-12);
                testCase.verifyEqual(geometry.Height,entry.ellipses.height,AbsTol=1e-12);
            end
        end
    end
    methods (Static, Access=private)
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
