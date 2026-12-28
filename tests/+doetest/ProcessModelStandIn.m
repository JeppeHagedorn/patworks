classdef ProcessModelStandIn
    %ProcessModelStandIn - Known answers in place of a GaussianProcessModel
    %   A model of two factors, Temperature and pH, and two responses, with
    %   the one method that addRuns calls. Its numbers can be checked by hand.
    properties
        Blocks = [1; 1]
        ResponseNames = ["Yield", "Impurity"]
    end
    methods
        function [average, covariance] = jointPrediction(obj, runs, options)
            %jointPrediction - As patworks.doe.GaussianProcessModel
            %   Averages Temperature + pH and Temperature*pH, 10 more in a block
            %   that the model knows. Covariance 1 or 2 on the diagonal and half
            %   of it between runs of one block.
            arguments
                obj (1,1) doetest.ProcessModelStandIn
                runs {mustBeA(runs, 'table')}
                options.Blocks = []
            end
            labels = string(options.Blocks);
            average = [runs.Temperature + runs.pH, runs.Temperature.*runs.pH] + ...
                10*ismember(labels, string(obj.Blocks));
            shared = 0.5*(labels == labels.') + 0.5*eye(height(runs));
            covariance = cat(3, shared, 2*shared);
        end
    end
end
