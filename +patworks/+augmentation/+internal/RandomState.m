classdef RandomState < handle
    %RandomState - Private random stream used by the augmenters
    %   OBJ = RandomState(SEED) creates a Mersenne Twister stream
    %   (RandStream "mt19937ar") seeded with an integer between zero and
    %   2^32-1. SEED defaults to zero. This handle advances on each draw and
    %   never touches the MATLAB global stream.
    %
    %   A scalar SHAPE means [1,N]; otherwise SHAPE is the result size.
    %
    %   RandomState functions:
    %       uniform     - Draw uniform values in a half-open interval
    %       normal      - Draw Gaussian values
    %       exponential - Draw exponential values with the given scale
    %       poisson     - Draw counts with the supplied per-element rates
    %       randint     - Draw integers with an exclusive upper bound
    %       choice      - Draw values independently with replacement
    %       getState    - Export the generator state
    %       setState    - Restore an exported state
    %
    %   Poisson draws use Knuth's multiplication method for rates below 10
    %   and Hormann's transformed rejection (PTRS) otherwise (W. Hormann,
    %   Insurance: Mathematics and Economics 12, 39-45, 1993).
    %
    %   See also RandStream, patworks.augmentation.seedGlobalRandomState

    properties (Access = private)
        Stream
    end

    methods
        function obj = RandomState(seed)
            arguments
                seed (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative,mustBeLessThanOrEqual(seed,4294967295)} = 0
            end
            obj.Stream = RandStream("mt19937ar","Seed",double(seed));
        end

        function Y = uniform(obj,low,high,shape)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                low (1,1) {mustBeNumeric,mustBeReal,mustBeFinite}
                high (1,1) {mustBeNumeric,mustBeReal,mustBeFinite}
                shape {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = [1 1]
            end
            low = double(low);
            high = double(high);
            if high < low || ~isfinite(high-low)
                error('patworks:augmentation:InvalidRandomBounds', ...
                    'Uniform bounds must define a finite nonnegative interval.');
            end
            Y = low+(high-low)*rand(obj.Stream,resultDimensions(shape));
        end

        function Y = normal(obj,location,scale,shape)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                location (1,1) {mustBeNumeric,mustBeReal,mustBeFinite}
                scale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}
                shape {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = [1 1]
            end
            Y = double(location)+double(scale)*randn(obj.Stream,resultDimensions(shape));
        end

        function Y = exponential(obj,scale,shape)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                scale (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}
                shape {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = [1 1]
            end
            % rand never returns exactly 0 or 1, so -log(U) is finite.
            Y = -double(scale)*log(rand(obj.Stream,resultDimensions(shape)));
        end

        function Y = poisson(obj,rates)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                rates {mustBeNumeric,mustBeReal,mustBeFinite,mustBeNonnegative}
            end
            if ~ismatrix(rates) || any(rates > flintmax/2,'all')
                error('patworks:augmentation:InvalidPoissonRate', ...
                    'Rates must be a matrix of finite rates below flintmax/2.');
            end
            Y = zeros(size(rates));
            rates = double(rates);
            for index = 1:numel(rates)
                rate = rates(index);
                if rate == 0
                    continue
                elseif rate < 10
                    Y(index) = knuthPoisson(obj.Stream,rate);
                else
                    Y(index) = ptrsPoisson(obj.Stream,rate);
                end
            end
        end

        function Y = randint(obj,low,exclusiveHigh,shape)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                low (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger}
                exclusiveHigh (1,1) {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger}
                shape {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = [1 1]
            end
            low = double(low);
            exclusiveHigh = double(exclusiveHigh);
            if exclusiveHigh-low < 1 || any(abs([low,exclusiveHigh]) > flintmax)
                error('patworks:augmentation:InvalidRandomBounds', ...
                    'Integer bounds must have positive exactly representable span.');
            end
            dimensions = resultDimensions(shape);
            if exclusiveHigh-low == 1
                Y = low*ones(dimensions);   % a single value needs no draw
                return
            end
            Y = double(randi(obj.Stream,[low,exclusiveHigh-1],dimensions));
        end

        function Y = choice(obj,values,shape)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                values {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector,mustBeNonempty}
                shape {mustBeNumeric,mustBeReal,mustBeFinite,mustBeInteger,mustBeNonnegative} = [1 1]
            end
            indices = obj.randint(1,numel(values)+1,shape);
            Y = reshape(values(indices),size(indices));
        end

        function state = getState(obj)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
            end
            state = struct('Generator',"mt19937ar",'State',obj.Stream.State);
        end

        function setState(obj,state)
            arguments
                obj (1,1) patworks.augmentation.internal.RandomState
                state (1,1) {mustBeA(state,'struct')}
            end
            if ~all(isfield(state,{'Generator','State'})) || ...
                    ~(isstring(state.Generator) || ischar(state.Generator)) || ...
                    string(state.Generator) ~= "mt19937ar" || ...
                    ~isa(state.State,'uint32') || numel(state.State) ~= numel(obj.Stream.State)
                error('patworks:augmentation:InvalidRandomState', ...
                    'State must come from getState of an mt19937ar RandomState.');
            end
            obj.Stream.State = reshape(state.State,size(obj.Stream.State));
        end
    end
end

function dimensions = resultDimensions(shape)
    if isempty(shape)
        dimensions = [1 0];
    elseif isscalar(shape)
        dimensions = [1 double(shape)];
    else
        dimensions = double(shape(:).');
    end
end

function count = knuthPoisson(stream,rate)
    % Multiply uniforms until the product drops below exp(-rate).
    limit = exp(-rate);
    product = rand(stream);
    count = 0;
    while product > limit
        count = count+1;
        product = product*rand(stream);
    end
end

function count = ptrsPoisson(stream,rate)
    % Hormann (1993) transformed rejection with squeeze, valid for rate >= 10.
    logRate = log(rate);
    b = 0.931+2.53*sqrt(rate);
    a = -0.059+0.02483*b;
    inverseAlpha = 1.1239+1.1328/(b-3.4);
    vr = 0.9277-3.6224/(b-2);
    while true
        u = rand(stream)-0.5;
        v = rand(stream);
        us = 0.5-abs(u);
        count = floor((2*a/us+b)*u+rate+0.43);
        if us >= 0.07 && v <= vr
            return
        end
        if count < 0 || (us < 0.013 && v > us)
            continue
        end
        if log(v)+log(inverseAlpha)-log(a/(us*us)+b) <= ...
                -rate+count*logRate-gammaln(count+1)
            return
        end
    end
end
