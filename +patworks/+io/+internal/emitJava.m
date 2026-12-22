function source = emitJava(steps, operation, width, name, schema,domain)
    % Keep long spectra out of the bytecode and string literal size limits.
    lines = ["// PATworks. Use finite numeric rows in the training column order."
        "public final class "+name+" {"
        "    private "+name+"() {}"
        "    public static final int N_FEATURES = "+width+";"
        ""
        "    private static double[] numbers(int size, String... chunks) {"
        "        double[] a = new double[size];"
        "        int i = 0;"
        "        for (String part : chunks)"
        "            for (String s : part.split("","")) a[i++] = Double.parseDouble(s);"
        "        if (i != size) throw new IllegalStateException(""Bad parameter count"");"
        "        return a;"
        "    }"
        ""
        "    private static double[] checked(double[] x) {"
        "        for (double v : x) if (!Double.isFinite(v))"
        "            throw new IllegalArgumentException(""Nonfinite input or intermediate result"");"
        "        return x;"
        "    }"
        ""
        "    private static double[] linear(double[] x, double[] a, double[] gain, double[] bias) {"
        "        double[] y = new double[bias.length];"
        "        for (int j = 0; j < y.length; j++) {"
        "            double sum = 0.0, correction = 0.0;"
        "            for (int i = 0; i < x.length; i++) {"
        "                double v = x[i] * a[j*x.length + i];"
        "                double next = sum + v;"
        "                correction += Math.abs(sum) >= Math.abs(v) ? (sum-next)+v : (v-next)+sum;"
        "                sum = next;"
        "            }"
        "            y[j] = (sum + correction)*gain[j] + bias[j];"
        "        }"
        "        return checked(y);"
        "    }"];
    if any(ismember([steps.Kind],["snv","window","scatter","row"]))
        lines = [lines
            ""
            "    private static boolean flat(double[] x) {"
            "        // Constant up to the rounding of its own values."
            "        double lo = x[0], hi = x[0];"
            "        for (double v : x) { lo = Math.min(lo, v); hi = Math.max(hi, v); }"
            "        return hi-lo <= x.length*Math.ulp(1.0)*Math.max(Math.abs(lo), Math.abs(hi));"
            "    }"];
    end
    if any([steps.Kind]=="snv")
        lines = [lines
            ""
            "    private static void snv(double[] x) {"
            "        double mean = 0;"
            "        for (double v : x) mean += v / x.length;"
            "        if (flat(x)) throw new IllegalArgumentException(""SNV requires a nonconstant spectrum"");"
            "        double norm = 0;"
            "        for (int i = 0; i < x.length; i++) {"
            "            x[i] -= mean;"
            "            norm = Math.hypot(norm, x[i]);"
            "        }"
            "        double sd = norm / Math.sqrt(x.length);"
            "        for (int i = 0; i < x.length; i++) x[i] /= sd;"
            "        checked(x);"
            "    }"];
    end
    signature = "    public static double[] "+operation+"(double[] row) {";
    if ~isempty(schema)
        signature = "    private static double[] ordered(double[] row) {";
        lines(1) = "// PATworks. Supply the fitted identity fields in Metadata.";
    end
    if any(ismember([steps.Kind],["select","window","scatter","row"])) || ~isempty(domain)
        lines = [lines; ""; rawHelpers(); ""];
    end
    if any([steps.Kind]=="row")
        lines = [lines; patworks.io.internal.rowRuntime(steps,"Java"); ""];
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
        tag = "S"+k;
        if step.Kind=="row"
            lines = [lines
                arrayText(tag+"_A",step.Scale)
                arrayText(tag+"_B",step.Matrix)]; %#ok<AGROW>
            run(end+1,1) = "        x = checked(rowStep(x,"""+step.Offset+""","+tag+"_A,"+tag+"_B));"; %#ok<AGROW>
            continue
        elseif step.Kind=="select"
            lines = [lines; arrayText(tag+"_KEEP",step.Offset)]; %#ok<AGROW>
            run(end+1,1) = "        x = select(x,"+tag+"_KEEP);"; %#ok<AGROW>
            continue
        elseif step.Kind=="zero"
            lines = [lines; arrayText(tag+"_ZERO",step.Offset)]; %#ok<AGROW>
            run(end+1,1) = "        for (double i : "+tag+"_ZERO) x[(int)i] = 0.0;"; %#ok<AGROW>
            continue
        elseif ismember(step.Kind,["window","scatter"])
            lines = [lines
                arrayText(tag+"_A",step.Offset)
                arrayText(tag+"_B",step.Scale)
                arrayText(tag+"_C",step.Matrix)]; %#ok<AGROW>
            b = tag+"_B";
            if step.Kind=="scatter"
                b = "(int)"+b+"[0]";
            end
            run(end+1,1) = "        x = "+step.Kind+"(x,"+tag+"_A,"+b+","+tag+"_C);"; %#ok<AGROW>
            continue
        elseif step.Kind=="snv"
            run(end+1,1) = "        snv(x);"; %#ok<AGROW>
            continue
        end
        lines = [lines
            arrayText(tag+"_OFFSET",step.Offset)
            arrayText(tag+"_SCALE",step.Scale)]; %#ok<AGROW>
        if step.Kind=="scale"
            run = [run
                "        for (int i=0; i<x.length; i++) x[i] = (x[i]-"+tag+"_OFFSET[i])/"+tag+"_SCALE[i];"
                "        checked(x);"]; %#ok<AGROW>
        else
            lines = [lines; arrayText(tag+"_COEF",step.Matrix)]; %#ok<AGROW>
            run(end+1,1) = "        x = linear(x, "+tag+"_COEF, "+tag+"_SCALE, "+tag+"_OFFSET);"; %#ok<AGROW>
        end
    end
    if ~isempty(domain)
        lines = [lines
            ""
            signature
            "        return finish(prepare(row));"
            "    }"
            ""
            "    private static double[] finish(double[] x) {"
            run
            "        return x;"
            "    }"];
        run = prefix;
        signature = "    private static double[] prepare(double[] row) {";
    end
    lines = [lines
        ""
        signature
        "        if (row == null || row.length != N_FEATURES)"
        "            throw new IllegalArgumentException(""Expected "" + N_FEATURES + "" input columns"");"
        "        double[] x = checked(row.clone());"
        run
        "        return x;"
        "    }"];
    if isempty(schema)
        lines = [lines
            ""
            "    public static double[][] "+operation+"Many(double[][] rows) {"
            "        double[][] out = new double[rows.length][];"
            "        for (int i=0; i<rows.length; i++) out[i] = "+operation+"(rows[i]);"
            "        return out;"
            "    }"];
    else
        lines = [lines; patworks.io.internal.emitFeatureSchema(schema,operation,"Java")];
    end
    if ~isempty(domain)
        for key = ["Mean","Scale","Projection","Loadings","ScoreScale","Center","LeverageMap","Limits"]
            lines = [lines; arrayText("D"+key,domain.(key))]; %#ok<AGROW>
        end
        args = "";
        row = "row";
        if ~isempty(schema)
            args = ", Metadata metadata";
            row = "align(row,featureOrder(metadata))";
        end
        block = replace(assessTemplate(),["@ARGS@","@ROW@","@N@"], ...
            [args,row,string(domain.Summary.CalibrationRows)]);
        lines = [lines; ""; block];
    end
    lines = [lines; "}"; ""];
    if patworks.io.internal.leadingImputer(steps)
        % NaN passes to the imputer; +Inf and -Inf stop here with the error
        % of the usual guard. checked() follows the imputer stage, so a gap
        % it does not fill cannot reach the output either.
        guard = "        double[] x = checked(row.clone());";
        at = find(lines==guard);
        lines = [lines(1:at-1)
            "        double[] x = row.clone();"
            "        for (double v : x) if (Double.isInfinite(v))"
            "            throw new IllegalArgumentException(""Nonfinite input or intermediate result"");"
            lines(at+1:end)];
        lines(1) = lines(1)+" NaN marks a missing channel; the fitted imputer fills it.";
    end
    source = join(lines,newline);
end

function lines = arrayText(name,values)
    % 512 doubles per literal keeps every constant below Java's 65535 bytes.
    if isempty(values)
        lines = "    private static final double[] "+name+" = new double[0];";
        return
    end
    words = compose("%.17g",values(:));
    chunks = strings(ceil(numel(words)/512),1);
    for i=1:numel(chunks)
        range = (i-1)*512+1:min(i*512,numel(words));
        chunks(i) = "        """+join(words(range),",")+"""";
    end
    lines = ["    private static final double[] "+name+" = numbers("+numel(values)+","
        join(chunks,","+newline)+");"];
end

function lines = rawHelpers()
    lines = [
        "    private static double dot(double[] a, int i, double[] b, int j, int n) {"
        "        double sum = 0, c = 0;"
        "        for (int k = 0; k < n; k++) {"
        "            double v = a[i+k]*b[j+k], next = sum+v;"
        "            c += Math.abs(sum) >= Math.abs(v) ? (sum-next)+v : (v-next)+sum;"
        "            sum = next;"
        "        }"
        "        return sum+c;"
        "    }"
        ""
        "    private static double[] select(double[] x, double[] idx) {"
        "        double[] y = new double[idx.length];"
        "        for (int i=0; i<idx.length; i++) y[i] = x[(int)idx[i]];"
        "        return y;"
        "    }"
        ""
        "    private static double[] window(double[] x, double[] idx, double[] k, double[] edges) {"
        "        int w = k.length, n = idx.length-w+1, h = edges.length/(2*w);"
        "        double[] padded = new double[idx.length], y = new double[n];"
        "        boolean zeroPadded = false;"
        "        for (double i : idx) if (i == 0) zeroPadded = true;"
        "        if (!zeroPadded && flat(x)) {"
        "            // Smoothing weights sum to 1, derivative weights to 0."
        "            double sum = 0;"
        "            for (double v : k) sum += v;"
        "            java.util.Arrays.fill(y, x[0]*Math.rint(sum));"
        "            return y;"
        "        }"
        "        for (int i=0; i<idx.length; i++)"
        "            if (idx[i] != 0) padded[i] = x[(int)idx[i]-1];"
        "        for (int j=h; j<n-h; j++) y[j] = dot(padded,j,k,0,w);"
        "        for (int j=0; j<h; j++) {"
        "            y[j] = dot(x,0,edges,j*w,w);"
        "            y[n-h+j] = dot(x,n-w,edges,(j+h)*w,w);"
        "        }"
        "        return checked(y);"
        "    }"
        ""
        "    private static double[] scatter(double[] x, double[] weights, int ref, double[] basis) {"
        "        int p = x.length, m = basis.length/(2*p);"
        "        double[] used = new double[p];"
        "        int count = 0;"
        "        for (int i=0; i<p; i++) if (weights[i] != 0) used[count++] = x[i];"
        "        if (flat(java.util.Arrays.copyOf(used, count)))"
        "            throw new IllegalArgumentException(""Scatter correction of a flat spectrum"");"
        "        double[] z = new double[p], coeff = new double[m];"
        "        double scale = 0;"
        "        for (int i=0; i<p; i++) {"
        "            z[i] = x[i]*weights[i];"
        "            scale += Math.abs(z[i]*basis[ref*p+i]);"
        "        }"
        "        for (int j=0; j<m; j++) coeff[j] = dot(z,0,basis,j*p,p);"
        "        checked(coeff);"
        "        double slope = coeff[ref];"
        "        if (Math.abs(slope) <= p*Math.ulp(1.0)*scale)"
        "            throw new IllegalArgumentException(""Scatter correction has an unresolved slope"");"
        "        double[] y = new double[p];"
        "        for (int i=0; i<p; i++) {"
        "            double b = 0, c = 0;"
        "            for (int j=0; j<m; j++) {"
        "                double v = coeff[j]*basis[(m+j)*p+i], next = b+v;"
        "                c += Math.abs(b) >= Math.abs(v) ? (b-next)+v : (v-next)+b;"
        "                b = next;"
        "            }"
        "            y[i] = (x[i]-(b+c))/slope;"
        "        }"
        "        return checked(y);"
        "    }"];
end

function lines = assessTemplate()
    lines = [
        "    public static final class Assessment {"
        "        public final double[] output;"
        "        public final double t2, q, leverage;"
        "        public final double t2Limit = DLimits[0], qLimit = DLimits[1], leverageLimit = DLimits[2];"
        "        public final boolean t2Flag, qFlag, leverageFlag, outsideDomain;"
        "        // Advisory: a distance equals its limit up to rounding. No flag changes."
        "        public final boolean nearLimit;"
        ""
        "        private Assessment(double[] output, double t2, double q, double h) {"
        "            this.output = output;"
        "            this.t2 = t2;"
        "            this.q = q;"
        "            this.leverage = h;"
        "            t2Flag = t2 > t2Limit;"
        "            qFlag = q > qLimit;"
        "            leverageFlag = h > leverageLimit;"
        "            outsideDomain = t2Flag || qFlag || leverageFlag;"
        "            nearLimit = near(t2,t2Limit) || near(q,qLimit) || near(h,leverageLimit);"
        "        }"
        ""
        "        private static boolean near(double v, double limit) {"
        "            double tol = (DMean.length+DScoreScale.length+2)*Math.ulp(1.0);"
        "            return Math.abs(v-limit) <= tol*Math.max(v,limit);"
        "        }"
        "    }"
        ""
        "    public static Assessment assess(double[] row@ARGS@) {"
        "        double[] x = prepare(@ROW@);"
        "        int p = x.length, a = DScoreScale.length;"
        "        double[] z = new double[p], centered = new double[a], magnitude = new double[a];"
        "        for (int i=0; i<p; i++) z[i] = (x[i]-DMean[i])/DScale[i];"
        "        double[] r = checked(z).clone();"
        "        for (int j=0; j<a; j++) {"
        "            double score = dot(z,0,DProjection,j*p,p);"
        "            centered[j] = score-DCenter[j];"
        "            magnitude[j] = score/DScoreScale[j];"
        "            for (int i=0; i<p; i++) r[i] -= score*DLoadings[j*p+i];"
        "        }"
        "        for (int i=0; i<p; i++) r[i] *= DScale[i];"
        "        double[] u = new double[a];"
        "        for (int j=0; j<a; j++) u[j] = dot(centered,0,DLeverageMap,j*a,a);"
        "        double t2 = dot(magnitude,0,magnitude,0,a);"
        "        double q = dot(r,0,r,0,p);"
        "        double h = 1.0/@N@ + dot(u,0,u,0,a);"
        "        checked(new double[]{t2,q,h});"
        "        return new Assessment(finish(x), t2, q, h);"
        "    }"];
end
