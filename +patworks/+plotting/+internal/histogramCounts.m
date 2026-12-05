function [counts,edges] = histogramCounts(values,bins,density,integerInput)
    %histogramCounts - Histogram counts or densities with named bin-width rules
    %   BINS is a rule name, a positive bin count or an increasing edge
    %   vector. Rules: "sqrt", "sturges", "rice", "scott", "doane", "fd"
    %   (Freedman-Diaconis), "auto" (the smaller of Sturges and
    %   max(FD, sqrt/2)) and "stone" (least-squares cross-validation).
    %   The rightmost bin includes its right edge.
    arguments
        values {mustBeNumeric,mustBeReal,mustBeFinite,mustBeVector,mustBeNonempty}
        bins = "auto"
        density (1,1) {mustBeA(density,'logical')} = true
        integerInput (1,1) {mustBeA(integerInput,'logical')} = false
    end
    values = double(values(:));
    generated = false;
    if ischar(bins) || isstring(bins)
        mustBeTextScalar(bins);
        rule = string(bins);
        mustBeMember(rule,["auto","fd","doane","scott","rice","sturges","sqrt","stone"]);
        [first,last] = outerEdges(values);
        width = binWidth(values,rule);
        if width ~= 0
            if integerInput && width < 1
                width = 1;
            end
            number = ceil((last-first)/width);
        else
            number = 1;
        end
        generated = true;
    elseif isnumeric(bins) && isreal(bins) && isscalar(bins)
        if ~isfinite(bins) || bins < 1 || fix(bins) ~= bins
            error('patworks:plotting:InvalidBins', ...
                'A scalar Bins value must be a positive integer.');
        end
        [first,last] = outerEdges(values);
        number = double(bins);
        generated = true;
    elseif isnumeric(bins) && isreal(bins) && isvector(bins) && ~isempty(bins)
        edges = double(bins(:));
        if any(edges(1:end-1) > edges(2:end))
            error('patworks:plotting:InvalidBins', ...
                'Explicit histogram edges must increase monotonically.');
        end
    else
        error('patworks:plotting:InvalidBins', ...
            'Bins must be a supported rule, positive integer, or edge vector.');
    end
    if generated
        if ~isfinite(number) || number < 1
            error('patworks:plotting:InvalidBins', ...
                'The requested bin rule does not produce finite-sized bins.');
        end
        edges = (0:number).' * ((last-first)/number) + first;
        edges(end) = last;
        if any(edges(1:end-1) >= edges(2:end))
            error('patworks:plotting:InvalidBins', ...
                'Too many histogram bins for the data range.');
        end
    end
    % Cumulative binary searches preserve explicit repeated edges. They also
    % avoid constructing one logical sample vector for every histogram bin.
    sorted = sort(values);
    cumulative = zeros(size(edges));
    for index = 1:numel(edges)
        cumulative(index) = insertionCount(sorted,edges(index),false);
    end
    cumulative(end) = insertionCount(sorted,edges(end),true);
    counts = diff(cumulative);
    if density
        counts = counts./diff(edges)/sum(counts);
    end
end

function [first,last] = outerEdges(values)
    first = min(values);
    last = max(values);
    if first == last
        first = first-0.5;
        last = last+0.5;
    end
end

function width = binWidth(values,rule)
    n = numel(values);
    spread = max(values)-min(values);
    switch rule
        case "sqrt"
            width = spread/sqrt(n);
        case "sturges"
            width = spread/(log2(n)+1);
        case "rice"
            width = spread/(2*n^(1/3));
        case "scott"
            width = (24*sqrt(pi)/n)^(1/3)*std(values,1);
        case "doane"
            width = 0;
            if n > 2
                sigma = std(values,1);
                if sigma > 0
                    standardError = sqrt(6*(n-2)/((n+1)*(n+3)));
                    skew = mean(((values-mean(values))/sigma).^3);
                    width = spread/(1+log2(n)+log2(1+abs(skew)/standardError));
                end
            end
        case "fd"
            width = 2*(linearQuantile(values,0.75)- ...
                linearQuantile(values,0.25))*n^(-1/3);
        case "auto"
            freedman = binWidth(values,"fd");
            squareRoot = binWidth(values,"sqrt");
            sturges = binWidth(values,"sturges");
            width = min(max(freedman,squareRoot/2),sturges);
        case "stone"
            width = stoneWidth(values,spread);
    end
end

function width = stoneWidth(values,spread)
    %stoneWidth - Bin width minimising the least-squares cross-validation risk
    %   For m equal bins of width h with relative frequencies p_k, the
    %   leave-one-out estimate of the integrated squared error is
    %   J(h) = (2 - (n+1)*sum(p_k.^2)) / ((n-1)*h)
    %   (Rudemo 1982, Scand. J. Statist. 9:65-78; Stone 1984). The bin count
    %   is searched over 1..max(100, floor(sqrt(n))).
    n = numel(values);
    width = 0;
    if n <= 1 || spread == 0
        return
    end
    largest = max(100,floor(sqrt(n)));
    risk = inf(largest,1);
    low = min(values);
    for m = 1:largest
        h = spread/m;
        edges = low+(0:m)*h;
        edges(end) = max(values);
        p = histcounts(values,edges)/n;
        risk(m) = (2-(n+1)*sum(p.^2))/((n-1)*h);
    end
    [~,best] = min(risk);
    if best == largest
        warning('patworks:plotting:SuboptimalBins', ...
            'The cross-validated bin count reached the search limit.');
    end
    width = spread/best;
end

function value = linearQuantile(values,probability)
    ordered = sort(values);
    position = 1+(numel(ordered)-1)*probability;
    left = floor(position);
    right = ceil(position);
    fraction = position-left;
    if fraction < 0.5
        value = ordered(left)+(ordered(right)-ordered(left))*fraction;
    else
        value = ordered(right)-(ordered(right)-ordered(left))*(1-fraction);
    end
end

function count = insertionCount(ordered,edge,inclusive)
    if isnan(edge)
        count = numel(ordered);
        return
    end
    left = 1;
    right = numel(ordered)+1;
    while left < right
        middle = floor((left+right)/2);
        before = ordered(middle) < edge;
        if inclusive
            before = before || ordered(middle) == edge;
        end
        if before
            left = middle+1;
        else
            right = middle;
        end
    end
    count = left-1;
end
