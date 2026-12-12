function result = movingBlockSD(X, options)
    %movingBlockSD - Follow blend uniformity with the moving-block standard deviation
    %   R = patworks.monitoring.movingBlockSD(X) takes spectra recorded in
    %   time order (one scan per row, for example NIR scans of a blender) and
    %   computes, for every block of BlockSize consecutive scans, the standard
    %   deviation of each variable across the block. One number per block
    %   summarises them. While the blend is still changing the value is high;
    %   it falls to the noise level of repeated scans when successive scans
    %   look alike. Threshold=T adds the end point: the first scan at which
    %   the value has stayed below T for Consecutive blocks in a row.
    %
    %   X can also be one column of predicted contents (one prediction per
    %   scan); Relative=true then gives the moving-block relative standard
    %   deviation in percent.
    %
    %   Inputs:
    %       X - scans in time order (rows) by variables, or SpectralData. Apply
    %           the same preprocessing as for the reference noise level first
    %           (commonly SNV and a derivative), and keep only informative
    %           variables.
    %
    %   Options:
    %       BlockSize   - scans per block (10; at least 2)
    %       Statistic   - how the per-variable SDs of a block become one value:
    %                     "mean" (default, Sekulic et al.), "pooled" (root
    %                     mean variance) or "max" (the worst variable)
    %       Relative    - true divides each SD by the absolute block mean of
    %                     its variable and multiplies by 100 (% RSD; meant
    %                     for predicted contents, not for derivative spectra;
    %                     default false)
    %       Threshold   - end-point limit in the units of Value ([] = no end
    %                     point). Take it from scans of a blend known to be
    %                     uniform or from repeated scans of a static sample.
    %       Consecutive - blocks in a row that must be below Threshold (1)
    %       Time        - one time stamp per scan (numeric, datetime or
    %                     duration); returned for each block and the end point
    %
    %   Result (struct):
    %       Value          - one value per block, (n - BlockSize + 1)-by-1
    %       VariableSD     - SD (or % RSD) per block (rows) and variable
    %       Block          - [first last] scan of each block
    %       Index          - last scan of each block (when Value was known)
    %       Time           - Time(Index), or Index when no Time was given
    %       BelowThreshold - Value < Threshold per block ([] without Threshold)
    %       EndPoint       - scan at which the end point was reached (NaN if
    %                        never, or without Threshold)
    %       EndPointBlock, EndPointTime - its block number and time stamp
    %       BlockSize, Statistic, Relative, Threshold, Consecutive
    %
    %   Notes:
    %       Each block is declared at its last scan, so EndPoint is the scan at
    %       which a real-time rule would have stopped the blender. Successive
    %       blocks share BlockSize-1 scans: the values are strongly correlated
    %       and Consecutive counts overlapping blocks. A low value shows that
    %       the scans stopped changing, not that the blend has the target
    %       composition: check the content with a calibration as well.
    %       Reference: Sekulic et al. (1996), Anal. Chem. 68, 509-513.
    %       Guide: docs/MONITORING.md.
    %
    %   Example:
    %       t = (1:60)';
    %       mixing = exp(-t/8) .* sin(t);                % dies out as the blend mixes
    %       X = 1 + mixing * [0.2 0.5 0.3] + 0.002 * cos(7 * t) * [1 -1 1];
    %       R = patworks.monitoring.movingBlockSD(X, BlockSize=8, Threshold=0.01, Consecutive=3);
    %       fprintf("End point at scan %d\n", R.EndPoint);
    %
    %   See also patworks.monitoring.variogram, patworks.monitoring.BatchMonitor,
    %       patworks.monitoring.ResidualControlChart, movstd
    arguments
        X
        options.BlockSize (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBeGreaterThanOrEqual(options.BlockSize, 2)} = 10
        options.Statistic (1,1) string {mustBeMember(options.Statistic, ...
            ["mean", "pooled", "max"])} = "mean"
        options.Relative (1,1) {mustBeA(options.Relative, 'logical')} = false
        options.Threshold double {mustBeScalarOrEmpty, mustBeReal, mustBeFinite, ...
            mustBePositive} = []
        options.Consecutive (1,1) double {mustBeReal, mustBeFinite, mustBeInteger, ...
            mustBePositive} = 1
        options.Time = []
    end
    X = patworks.internal.matrix(patworks.internal.unwrapData(X));
    n = size(X, 1);
    blockSize = options.BlockSize;
    if n < blockSize
        error('patworks:monitoring:MovingBlockLength', ...
            'X has %d scans; at least BlockSize = %d are required.', n, blockSize);
    end
    numBlocks = n - blockSize + 1;
    last = (blockSize:n).';
    time = last;
    if ~isempty(options.Time)
        stamps = options.Time;
        if ~(isnumeric(stamps) || isdatetime(stamps) || isduration(stamps)) || ...
                ~isvector(stamps) || numel(stamps) ~= n
            error('patworks:monitoring:MovingBlockTime', ...
                'Time must be a numeric, datetime or duration vector with one value per scan.');
        end
        stamps = stamps(:);
        time = stamps(last);
    end

    variableSD = movstd(X, [blockSize - 1, 0], 0, 1, Endpoints="discard");
    if options.Relative
        blockMean = movmean(X, [blockSize - 1, 0], 1, Endpoints="discard");
        if any(blockMean == 0, 'all')
            error('patworks:monitoring:MovingBlockZeroMean', ...
                'Relative=true needs block means different from zero in every variable.');
        end
        variableSD = 100 * variableSD ./ abs(blockMean);
    end
    switch options.Statistic
        case "mean"
            value = mean(variableSD, 2);
        case "pooled"
            value = sqrt(mean(variableSD.^2, 2));
        otherwise
            value = max(variableSD, [], 2);
    end

    below = [];
    endPointBlock = NaN;
    endPoint = NaN;
    endPointTime = missingLike(time);
    if ~isempty(options.Threshold)
        below = value < options.Threshold;
        needed = options.Consecutive;
        if numBlocks >= needed
            counts = conv(double(below), ones(needed, 1), 'valid');
            first = find(counts == needed, 1);
            if ~isempty(first)
                endPointBlock = first + needed - 1;
                endPoint = last(endPointBlock);
                endPointTime = time(endPointBlock);
            end
        end
    end

    result = struct('Value', value, 'VariableSD', variableSD, ...
        'Block', [last - blockSize + 1, last], 'Index', last, 'Time', time, ...
        'BelowThreshold', below, 'EndPoint', endPoint, ...
        'EndPointBlock', endPointBlock, 'EndPointTime', endPointTime, ...
        'BlockSize', blockSize, 'Statistic', options.Statistic, ...
        'Relative', options.Relative, 'Threshold', options.Threshold, ...
        'Consecutive', options.Consecutive);
end

function value = missingLike(time)
    % A missing scalar of the class of the time stamps (NaN, NaT or NaN duration).
    if isdatetime(time)
        value = NaT;
        value.TimeZone = time.TimeZone;
    elseif isduration(time)
        value = seconds(NaN);
    else
        value = NaN;
    end
end
