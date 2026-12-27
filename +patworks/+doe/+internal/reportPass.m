function reportPass(progressFcn, start, numStarts, pass, phase)
    %reportPass - Tell the caller of a design search how far it is
    %   reportPass(FCN, START, NUMSTARTS, PASS, PHASE) calls STOP = FCN(INFO)
    %   after a pass of exchangeDesign or exchangeStructured. INFO is a scalar
    %   struct with
    %       Start, NumStarts - number of the random start, and how many there are
    %       Pass             - number of the pass within this phase of the start
    %       Phase            - "d", or "i" for the second part of an I-optimal
    %                          search
    %   It does nothing when FCN is empty.
    %
    %   Errors: patworks:doe:SearchStopped when FCN returns true. There is no
    %   partial result: it would depend on the clock and could not be repeated
    %   from the settings of the search. patworks:doe:ProgressFcn when FCN
    %   returns a value that is not one logical value. A function without an
    %   output raises MATLAB's own error; it is not caught here because that
    %   would also hide errors inside FCN.
    %
    %   See also exchangeDesign, exchangeStructured, patworks.doe.design
    if isempty(progressFcn), return, end
    stop = progressFcn(struct('Start', start, 'NumStarts', numStarts, 'Pass', pass, ...
        'Phase', phase));
    if ~islogical(stop) || ~isscalar(stop)
        error('patworks:doe:ProgressFcn', ...
            'ProgressFcn must return true to stop the search or false to go on.');
    end
    if stop
        error('patworks:doe:SearchStopped', 'The search was stopped; no plan was made.');
    end
end
