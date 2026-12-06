classdef (Abstract) ReweightedWhittaker < patworks.Transformer
    %ReweightedWhittaker - Shared warm-start Whittaker baseline engine

    properties (SetAccess = protected)
        Lambda = 1e4
        MaxIterations = 100
        MaxIterationsAfterWarmStart = 20
        Solver = "banded"
        NJobs = "auto"
        InitialWeights_ = []
    end

    properties (Access = private)
        ScaledPenalty_ = []
        InitialFactors_ = struct()
    end

    methods (Access = protected)
        function obj = fitCore(obj, X)
            nFeatures = size(X, 2);
            obj.ScaledPenalty_ = obj.Lambda * ...
                patworks.preprocessing.internal.whittakerPenalty(nFeatures, obj.Solver);
            [~, obj.InitialWeights_] = runReweightedWhittaker( ...
                X(1, :), ones(1, nFeatures), obj.MaxIterations, [], ...
                obj.Lambda, obj.ScaledPenalty_, obj.Solver, obj.weightUpdater());
            obj.InitialFactors_ = patworks.preprocessing.internal.factorWhittaker( ...
                obj.ScaledPenalty_, obj.InitialWeights_, obj.Solver);
        end

        function Y = transformCore(obj, X)
            initialBaselines = patworks.preprocessing.internal.applyWhittakerFactors( ...
                obj.InitialFactors_, X);
            maxIterations = min(obj.MaxIterations, obj.MaxIterationsAfterWarmStart);
            if isempty(obj.NJobs) || (isnumeric(obj.NJobs) && obj.NJobs == 1)
                Y = obj.correctRows(X, initialBaselines, maxIterations);
            else
                Y = patworks.internal.parallelRows(size(X, 1), obj.NJobs, ...
                    @(first, last) obj.correctRows( ...
                        X(first:last, :), initialBaselines(first:last, :), maxIterations));
            end
        end

        function Y = correctRows(obj, X, initialBaselines, maxIterations)
            lambda = obj.Lambda;
            scaledPenalty = obj.ScaledPenalty_;
            solverType = obj.Solver;
            initialWeights = obj.InitialWeights_;
            updater = obj.weightUpdater();
            Y = zeros(size(X));
            for rowIndex = 1:size(X, 1)
                baseline = runReweightedWhittaker( ...
                    X(rowIndex, :), initialWeights, maxIterations, ...
                    initialBaselines(rowIndex, :), lambda, scaledPenalty, solverType, updater);
                Y(rowIndex, :) = X(rowIndex, :) - baseline;
            end
        end
    end

    methods (Abstract, Access = protected)
        updater = weightUpdater(obj)
    end

    properties (Dependent, Hidden, SetAccess = private)
        SolverType % deprecated: use Solver
    end

    methods
        function value = get.SolverType(obj)
            value = obj.Solver;
        end

        function obj = set.SolverType(obj, value)
            % Lets objects saved before the rename load their value.
            obj.Solver = value;
        end
    end

    properties (Dependent, Hidden, SetAccess = private)
        MaxIterAfterWarmstart % deprecated: use MaxIterationsAfterWarmStart
    end

    methods
        function value = get.MaxIterAfterWarmstart(obj)
            value = obj.MaxIterationsAfterWarmStart;
        end

        function obj = set.MaxIterAfterWarmstart(obj, value)
            % Lets objects saved before the rename load their value.
            obj.MaxIterationsAfterWarmStart = value;
        end
    end
end

function [baseline, weights] = runReweightedWhittaker( ...
        spectrum, weights, maxIterations, firstBaseline, lambda, scaledPenalty, solverType, updater)
    for iteration = 0:maxIterations-1
        if iteration == 0 && ~isempty(firstBaseline)
            baseline = firstBaseline;
        else
            baseline = patworks.preprocessing.internal.solveWhittaker( ...
                spectrum, weights, lambda, scaledPenalty, solverType, true);
        end
        [weights, converged] = updater(spectrum, baseline, weights, iteration);
        if converged
            break
        end
    end
end
