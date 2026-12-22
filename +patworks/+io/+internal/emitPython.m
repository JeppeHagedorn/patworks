function source = emitPython(steps, operation, width, schema,domain)
    % Emit only numeric parameters and fixed, reviewed operations.
    lines = ["# PATworks. Use finite numeric rows in the training column order."
        "import math"
        "from numbers import Real"
        ""
        "N_FEATURES = "+width
        ""
        "def _checked(values):"
        "    if not all(math.isfinite(x) for x in values):"
        "        raise ValueError('Nonfinite input or intermediate result')"
        "    return values"
        ""
        "def _finite(f):"
        "    # Float powers and math.exp raise OverflowError where Java gives"
        "    # Infinity; report both as the nonfinite-input ValueError."
        "    def checked(*args, **kwargs):"
        "        try:"
        "            return f(*args, **kwargs)"
        "        except OverflowError:"
        "            raise ValueError('Nonfinite input or intermediate result') from None"
        "    checked.__name__, checked.__doc__ = f.__name__, f.__doc__"
        "    return checked"
        ""];
    if any(ismember([steps.Kind],["snv","window","scatter","row"]))
        lines = [lines
            "def _flat(values):"
            "    # Constant up to the rounding of its own values."
            "    lo, hi = min(values), max(values)"
            "    return hi - lo <= len(values)*2.220446049250313e-16*max(abs(lo), abs(hi))"
            ""];
    end
    if any([steps.Kind]=="snv")
        lines = [lines
            "def _snv(row):"
            "    if _flat(row):"
            "        raise ValueError('SNV requires a nonconstant spectrum')"
            "    mu = math.fsum(x / len(row) for x in row)"
            "    dif = [x - mu for x in row]"
            "    scale = max(map(abs, dif))"
            "    sd = scale * math.sqrt(math.fsum((x/scale)**2 for x in dif) / len(row))"
            "    return _checked([x/sd for x in dif])"
            ""];
    end
    entry = operation;
    if ~isempty(schema)
        entry = "_ordered";
        lines(1) = "# PATworks. Supply the fitted identity fields in the metadata dictionary.";
    end
    if any(ismember([steps.Kind],["select","window","scatter","row"])) || ~isempty(domain)
        lines = [lines; ""; rawHelpers(); ""];
    end
    if any([steps.Kind]=="row")
        lines = [lines; patworks.io.internal.rowRuntime(steps,"Python"); ""];
    end
    run = strings(0,1);
    prefix = strings(0,1);
    for k=1:numel(steps)
        if ~isempty(domain) && k==numel(steps)-1
            % Keep the exact prefix once for scoring and diagnostics.
            prefix = run;
            run = strings(0,1);
        end
        step = steps(k);
        tag = "_S"+k;
        switch step.Kind
            case "row"
                lines = [lines
                    tag+"_A = "+arrayText(step.Scale)
                    tag+"_B = "+arrayText(step.Matrix)]; %#ok<AGROW>
                run(end+1,1) = "    x = _checked(_row_step(x,'"+step.Offset+"',"+tag+"_A,"+tag+"_B))"; %#ok<AGROW>
            case "select"
                lines(end+1,1) = tag+"_KEEP = "+arrayText(step.Offset); %#ok<AGROW>
                run(end+1,1) = "    x = [x[i] for i in "+tag+"_KEEP]"; %#ok<AGROW>
            case "zero"
                lines(end+1,1) = tag+"_ZERO = "+arrayText(step.Offset); %#ok<AGROW>
                run = [run
                    "    for i in "+tag+"_ZERO:"
                    "        x[i] = 0.0"]; %#ok<AGROW>
            case {"window","scatter"}
                lines = [lines
                    tag+"_A = "+arrayText(step.Offset)
                    tag+"_B = "+arrayText(step.Scale)
                    tag+"_C = "+arrayText(step.Matrix)]; %#ok<AGROW>
                b = tag+"_B";
                if step.Kind=="scatter"
                    b = b+"[0]";
                end
                run(end+1,1) = "    x = _"+step.Kind+"(x, "+tag+"_A, "+b+", "+tag+"_C)"; %#ok<AGROW>
            case "scale"
                lines = [lines
                    tag+"_OFFSET = "+arrayText(step.Offset)
                    tag+"_SCALE = "+arrayText(step.Scale)]; %#ok<AGROW>
                run(end+1,1) = "    x = _checked([(v-c)/s for v,c,s in zip(x,"+ ...
                    tag+"_OFFSET,"+tag+"_SCALE)])"; %#ok<AGROW>
            case "snv"
                run(end+1,1) = "    x = _snv(x)"; %#ok<AGROW>
            case "linear"
                columns = strings(size(step.Matrix,2),1);
                for j=1:numel(columns)
                    columns(j) = "    "+arrayText(step.Matrix(:,j))+",";
                end
                lines = [lines
                    tag+"_COEF = ["
                    columns
                    "]"
                    tag+"_GAIN = "+arrayText(step.Scale)
                    tag+"_BIAS = "+arrayText(step.Offset)]; %#ok<AGROW>
                run = [run
                    "    x = _checked([math.fsum(v*w for v,w in zip(x,col))*g+b"
                    "                  for col,g,b in zip("+tag+"_COEF,"+tag+"_GAIN,"+tag+"_BIAS)])"]; %#ok<AGROW>
        end
    end
    if ~isempty(domain)
        lines = [lines
            ""
            "@_finite"
            "def "+entry+"(row):"
            "    return _finish(_prepare(row))"
            ""
            "@_finite"
            "def _finish(x):"
            run
            "    return x"];
        run = prefix;
        entry = "_prepare";
    end
    lines = [lines
        ""
        "@_finite"
        "def "+entry+"(row):"
        "    # One spectrum in, one list of output values out."
        "    values = list(row)"
        "    if len(values) != N_FEATURES:"
        "        raise ValueError(f'Expected {N_FEATURES} input columns')"
        "    if any(isinstance(v, bool) or not isinstance(v, Real) for v in values):"
        "        raise TypeError('Expected real numeric inputs')"
        "    x = _checked([float(v) for v in values])"
        run
        "    return x"
        ""];
    if isempty(schema)
        lines = [lines
            "def "+operation+"_many(rows):"
            "    return ["+operation+"(row) for row in rows]"
            ""];
    else
        lines = [lines; patworks.io.internal.emitFeatureSchema(schema,operation,"Python"); ""];
    end
    if ~isempty(domain)
        for key = ["Mean","Scale","Projection","Loadings","ScoreScale","Center","LeverageMap","Limits"]
            lines(end+1,1) = "_D"+key+" = "+arrayText(domain.(key)); %#ok<AGROW>
        end
        args = "";
        row = "row";
        if ~isempty(schema)
            args = ", metadata";
            row = "_align(row, _feature_order(metadata))";
        end
        block = replace(assessTemplate(),["@ARGS@","@ROW@","@N@"], ...
            [args,row,string(domain.Summary.CalibrationRows)]);
        lines = [lines; ""; block; ""];
    end
    if patworks.io.internal.leadingImputer(steps)
        % NaN passes to the imputer; +Inf and -Inf stop here with the error
        % of the usual guard. _checked follows the imputer stage, so a gap
        % it does not fill cannot reach the output either.
        guard = "    x = _checked([float(v) for v in values])";
        at = find(lines==guard);
        lines = [lines(1:at-1)
            "    x = [float(v) for v in values]"
            "    if any(math.isinf(v) for v in x):"
            "        raise ValueError('Nonfinite input or intermediate result')"
            lines(at+1:end)];
        lines(1) = lines(1)+" NaN marks a missing channel; the fitted imputer fills it.";
    end
    source = join(lines,newline);
end

function text = arrayText(values)
    if isempty(values)
        text = "[]";
        return
    end
    text = "[" + join(compose("%.17g",values(:)),", ") + "]";
end

function lines = rawHelpers()
    lines = [
        "def _window(x, idx, kernel, edges):"
        "    if 0 not in idx and _flat(x):"
        "        # Smoothing weights sum to 1, derivative weights to 0."
        "        return [x[0]*round(math.fsum(kernel))]*(len(idx) - len(kernel) + 1)"
        "    w = len(kernel)"
        "    padded = [0.0 if i == 0 else x[i-1] for i in idx]"
        "    n = len(idx) - w + 1"
        "    half = len(edges) // (2*w)"
        "    y = [0.0] * n"
        "    for j in range(half, n-half):"
        "        y[j] = math.fsum(padded[j+i]*v for i, v in enumerate(kernel))"
        "    for j in range(half):"
        "        y[j] = math.fsum(x[i]*edges[j*w+i] for i in range(w))"
        "        y[n-half+j] = math.fsum(x[n-w+i]*edges[(half+j)*w+i] for i in range(w))"
        "    return _checked(y)"
        ""
        ""
        "def _scatter(x, weights, ref, basis):"
        "    p = len(x)"
        "    if _flat([v for v, w in zip(x, weights) if w != 0]):"
        "        raise ValueError('Scatter correction of a flat spectrum')"
        "    m = len(basis) // (2*p)"
        "    z = _checked([a*b for a, b in zip(x, weights)])"
        "    coeff = _checked([math.fsum(z[i]*basis[j*p+i] for i in range(p)) for j in range(m)])"
        "    slope = coeff[ref]"
        "    scale = math.fsum(abs(z[i]*basis[ref*p+i]) for i in range(p))"
        "    if abs(slope) <= p * 2.220446049250313e-16 * scale:"
        "        raise ValueError('Scatter correction has an unresolved slope')"
        "    return _checked([(x[i]-math.fsum(coeff[j]*basis[(m+j)*p+i] for j in range(m)))/slope"
        "                     for i in range(p)])"];
end

function lines = assessTemplate()
    lines = [
        "@_finite"
        "def assess(row@ARGS@):"
        "    """"""Return output and calibration-relative diagnostics for one raw spectrum."""""""
        "    x = _prepare(@ROW@)"
        "    z = _checked([(v-c)/s for v,c,s in zip(x, _DMean, _DScale)])"
        "    p, a = len(z), len(_DScoreScale)"
        "    scores = _checked([math.fsum(z[i]*_DProjection[j*p+i] for i in range(p)) for j in range(a)])"
        "    residual = list(z)"
        "    for j, score in enumerate(scores):"
        "        for i in range(p):"
        "            residual[i] -= score*_DLoadings[j*p+i]"
        "    t2 = math.fsum((t/s)**2 for t,s in zip(scores, _DScoreScale))"
        "    q = math.fsum((r*s)**2 for r,s in zip(residual, _DScale))"
        "    centered = [t-c for t,c in zip(scores, _DCenter)]"
        "    h = 1.0/@N@ + math.fsum(math.fsum(centered[i]*_DLeverageMap[j*a+i]"
        "                                      for i in range(a))**2 for j in range(a))"
        "    _checked([t2, q, h])"
        "    lt, lq, lh = _DLimits"
        "    # Advisory: a distance equals its limit up to rounding. No flag changes."
        "    tol = (p+a+2)*2.220446049250313e-16"
        "    near = any(abs(v-c) <= tol*max(v, c) for v, c in zip((t2, q, h), _DLimits))"
        "    return dict(output=_finish(x), t2=t2, q=q, leverage=h, near_limit=near,"
        "                t2_limit=lt, q_limit=lq, leverage_limit=lh,"
        "                t2_flag=t2>lt, q_flag=q>lq, leverage_flag=h>lh,"
        "                outside_domain=t2>lt or q>lq or h>lh)"];
end
