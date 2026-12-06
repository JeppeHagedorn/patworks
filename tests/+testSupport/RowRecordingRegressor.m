classdef RowRecordingRegressor
    %RowRecordingRegressor - Test estimator that remembers its training rows
    %   The first column of X must hold a row identifier. fit stores the
    %   identifiers of the training rows; predict returns, for each row, 1
    %   when that row was used to fit this model and 0 otherwise. Out-of-fold
    %   predictions of a leak-free cross-validation are therefore all 0.

    properties (SetAccess = private)
        TrainingRows = zeros(0, 1)
        IsFitted = false
        NumFeaturesIn = 0
    end

    methods
        function obj = fit(obj, X, y, options)
            arguments
                obj
                X
                y %#ok<INUSA>
                options.Metadata = struct() %#ok<INUSA>
            end
            obj.TrainingRows = X(:, 1);
            obj.NumFeaturesIn = size(X, 2);
            obj.IsFitted = true;
        end

        function prediction = predict(obj, X, options)
            arguments
                obj
                X
                options.Metadata = struct() %#ok<INUSA>
            end
            prediction = double(ismember(X(:, 1), obj.TrainingRows));
        end

        function value = score(obj, X, y, options)
            %score - Negative mean squared error (crossValidate requires a score method)
            arguments
                obj
                X
                y
                options.SampleWeights = [] %#ok<INUSA>
                options.Metadata = struct() %#ok<INUSA>
            end
            value = -mean((obj.predict(X) - y(:)).^2);
        end
    end
end
