function lines = rowRuntime(steps,language)
    % Carry only the row operations exercised by this fitted model.
    selected = steps([steps.Kind]=="row");
    ops = [selected.Offset];
    if any(ops=="adaptive")
        ops(end+1) = "bandSolve";
    end
    if language=="Python"
        lines = pythonRows(ops);
    else
        lines = javaRows(ops);
        if any(ops=="beads")
            lines = [lines; ""; javaBandHelpers()];
        end
    end
end

function lines = pythonRows(ops)
    lines = [
        "def _row_step(x, op, a, b):"
        "    p = len(x)"
        ""
        "    def med(v):"
        "        v = sorted(v)"
        "        m = len(v)//2"
        "        return v[m] if len(v)%2 else v[m-1]/2+v[m]/2"
        ""
        "    def mean(v):"
        "        return math.fsum(u/len(v) for u in v)"
        ""
        "    def scaled(v, factor):"
        "        if not math.isfinite(factor) or factor == 0:"
        "            raise ValueError(f""{op}: undefined spectrum divisor"")"
        "        return [u/factor for u in v]"
        ""];
    if any(ismember(ops,["subtractMean"]))
        lines = [lines
        "    if op == ""subtractMean"":"
        "        c = mean([x[i] for i in a])"
        "        return [v-c for v in x]"];
    end
    if any(ismember(ops,["subtractLine"]))
        lines = [lines
        "    if op == ""subtractLine"":"
        "        y = [v-(x[0]+(x[-1]-x[0])*f) for v,f in zip(x,a)]"
        "        y[0] = y[-1] = 0.0"
        "        return y"];
    end
    if any(ismember(ops,["clip"]))
        lines = [lines
        "    if op == ""clip"":"
        "        return [max(v,0.0) if a[0] else abs(v) for v in x]"];
    end
    if any(ismember(ops,["minmax"]))
        lines = [lines
        "    if op == ""minmax"":"
        "        y = [v*b[i]+b[p+i] for i,v in enumerate(x)]"
        "        return [min(a[2],max(v,a[1])) for v in y] if a[0] else y"];
    end
    if any(ismember(ops,["range"]))
        lines = [lines
        "    if op == ""range"":"
        "        if a[0] and _flat(x):"
        "            raise ValueError(""Flat spectrum"")"
        "        c = min(x) if a[0] else 0"
        "        return scaled([v-c for v in x],max(x)-c)"];
    end
    if any(ismember(ops,["vector"]))
        lines = [lines
        "    if op == ""vector"":"
        "        z = scaled(x,max(map(abs,x)))"
        "        return scaled(z,math.fsum(abs(v)**a[0] for v in z)**(1.0/a[0]))"];
    end
    if any(ismember(ops,["divide"]))
        lines = [lines
        "    if op == ""divide"":"
        "        return [v/s for v,s in zip(x,a)]"];
    end
    if any(ismember(ops,["poisson"]))
        lines = [lines
        "    if op == ""poisson"":"
        "        return scaled(x,math.hypot(math.sqrt(abs(mean(x))),math.sqrt(a[0])) or 1)"];
    end
    if any(ismember(ops,["center"]))
        lines = [lines
        "    if op == ""center"":"
        "        band = [x[i] for i in a]"
        "        if _flat(band):"
        "            if b[1]:"
        "                raise ValueError(""Flat normalization interval"")"
        "            return [0.0]*p"
        "        c = mean(band)"
        "        peak = max(abs(v-c) for v in band)"
        "        z = [(v-c)/peak for v in x]"
        "        return scaled(z,math.sqrt(math.fsum(z[i]**2 for i in a)/(len(a)-1 if b[0] else 1)))"];
    end
    if any(ismember(ops,["pqn"]))
        lines = [lines
        "    if op == ""pqn"":"
        "        factor = med([x[i]/r for i,r in zip(a,b)])"
        "        if factor<=0:"
        "            raise ValueError(""Nonpositive PQN dilution"")"
        "        return scaled(x,factor)"];
    end
    if any(ismember(ops,["rnv"]))
        lines = [lines
        "    if op == ""rnv"":"
        "        ordered = sorted(x)"
        "        pos = 1+(p-1)*a[0]/100"
        "        lo,hi = ordered[math.floor(pos)-1],ordered[math.ceil(pos)-1]"
        "        f = pos-math.floor(pos)"
        "        cutoff = lo+f*(hi-lo) if f<0.5 else hi-(1-f)*(hi-lo)"
        "        low = [v for v in x if v<=cutoff]"
        "        c = mean(low)"
        "        return scaled([v-cutoff for v in x],math.sqrt(math.fsum((v-c)**2 for v in low)/len(low))+a[1])"];
    end
    if any(ismember(ops,["factor"]))
        lines = [lines
        "    if op == ""factor"":"
        "        f = math.fsum(v*w for v,w in zip(x,a))"
        "        if b[0]<0:"
        "            if f<=0:"
        "                raise ValueError(""Nonpositive optical path length"")"
        "        else:"
        "            _,e = math.frexp(max(map(abs,x)))"
        "            if abs(f)<=p*math.ldexp(1.0,max(-1074,e-53))*b[0]:"
        "                return x"
        "        return scaled(x,f)"];
    end
    if any(ismember(ops,["reference"]))
        lines = [lines
        "    if op == ""reference"":"
        "        f = math.fsum(u*v for u,v in zip(x,b)) if b else 1.0"
        "        return [v-f*r for v,r in zip(x,a)]"];
    end
    if any(ismember(ops,["intensity"]))
        lines = [lines
        "    if op == ""intensity"":"
        "        if a[0]==1:"
        "            return [10.0**(-v) for v in x]"
        "        if a[0]==2:"
        "            return [-math.log10(v) for v in x]"
        "        if a[0]==3:"
        "            if min(x)<=0:"
        "                raise ValueError(""Reflectance must be positive"")"
        "            return [(1-v)**2/(2*v) for v in x]"
        "        if min(x)<0:"
        "            raise ValueError(""Negative Kubelka-Munk input"")"
        "        return [1+v-math.sqrt((1+v)**2-1) for v in x]"];
    end
    if any(ismember(ops,["median"]))
        lines = [lines
        "    if op == ""median"":"
        "        padded = [0 if i<0 else x[i] for i in a]"
        "        return [med(padded[i:i+b[0]]) for i in range(p)]"];
    end
    if any(ismember(ops,["hampel"]))
        lines = [lines
        "    if op == ""hampel"":"
        "        y = list(x)"
        "        for i,v in enumerate(x):"
        "            z = x[max(0,i-a[0]):i+a[0]+1]"
        "            m = med(z)"
        "            sigma = 1.482602218505602*med([abs(t-m) for t in z])"
        "            if abs(v-m)>max(a[2],a[1]*sigma):"
        "                y[i] = m"
        "        return y"];
    end
    if any(ismember(ops,["topHat"]))
        lines = [lines
        "    if op == ""topHat"":"
        "        z = x"
        "        for fn in ([min,max,mean] if a[1] else [min,max]):"
        "            z = [fn(z[max(0,i-a[0]):i+a[0]+1]) for i in range(p)]"
        "        return [u-v for u,v in zip(x,z)]"];
    end
    if any(ismember(ops,["snip"]))
        lines = [lines
        "    if op == ""snip"":"
        "        z = [math.log(math.log(math.sqrt(v+1)+1)+1) for v in x] if a[2] else x[:]"
        "        start = z[:]"
        "        widths = range(1,min(a[0],(p-1)//2)+1)"
        "        for w in reversed(widths) if a[1] else widths:"
        "            z[w:p-w] = [min(z[i],(z[i-w]+z[i+w])/2) for i in range(w,p-w)]"
        "        if a[2]:"
        "            z = [u if v==s else min(u,(math.exp(math.exp(v)-1)-1)**2-1) for u,v,s in zip(x,z,start)]"
        "        return [u-v for u,v in zip(x,z)]"];
    end
    if any(ismember(ops,["hull"]))
        lines = [lines
        "    if op == ""hull"":"
        "        hull = []"
        "        for i,v in enumerate(x):"
        "            while len(hull)>=2:"
        "                l,r = hull[-2:]"
        "                if (r-l)*(v-x[l])-(x[r]-x[l])*(i-l)>0:"
        "                    break"
        "                hull.pop()"
        "            hull.append(i)"
        "        y = [0.0]*p"
        "        for l,r in zip(hull,hull[1:]):"
        "            for i in range(l+1,r):"
        "                y[i] = x[i]-(x[l]+(x[r]-x[l])*((i-l)/(r-l)))"
        "        return y"];
    end
    if any(ismember(ops,["project","sequential","vsn"]))
        lines = [lines
        "    if op in (""project"",""sequential"",""vsn""):"
        "        m = len(b)//(2*p)"
        "        if op==""vsn"":"
        "            z = scaled(x,max(map(abs,x)) or 1)"
        "        else:"
        "            z = [x[i]-a[i] for i in range(p)]"
        "        y = z[:]"
        "        for j in range(m):"
        "            source = y if op==""sequential"" else z"
        "            score = math.fsum(v*b[j*p+i] for i,v in enumerate(source))"
        "            for i in range(p):"
        "                y[i] -= score*b[(m+j)*p+i]"
        "        if op==""vsn"":"
        "            values = [a[i]*v for i,v in enumerate(y)]"
        "            c = mean(values)"
        "            s = math.sqrt(math.fsum((v-c)**2 for v in values)/(p-1))"
        "            if s<=8*p*2.220446049250313e-16*max(map(abs,a[:p])):"
        "                if a[p]:"
        "                    raise ValueError(""Unresolved VSN spread"")"
        "                return [0.0]*p"
        "            return scaled(y,s)"
        "        return y if a[p] else [a[i]+v for i,v in enumerate(y)]"];
    end
    if any(ismember(ops,["sinc"]))
        lines = [lines
        "    if op == ""sinc"":"
        "        h = len(a)//2"
        "        if b:"
        "            z = [x[i] if i>=0 else 0 for i in b]"
        "        elif p==1:"
        "            z = x*len(a)"
        "        else:"
        "            z = [x[0]-i*(x[1]-x[0]) for i in range(h,0,-1)]+x+["
        "                x[-1]+i*(x[-1]-x[-2]) for i in range(1,h+1)]"
        "        return [math.fsum(v*z[j+i] for i,v in enumerate(a)) for j in range(p)]"];
    end
    if any(ismember(ops,["fiber"]))
        lines = [lines
        "    if op == ""fiber"":"
        "        y = [0.0]*p"
        "        m = len(a)-1"
        "        for offset in range(0,p,m):"
        "            idx = b[offset:offset+m]"
        "            z = [x[j]/s for j,s in zip(idx,a)]"
        "            c = mean(z) if a[-1]==1 else med(z) if a[-1]==2 else 0"
        "            for j,v in zip(idx,z):"
        "                y[j] = v-c"
        "        return y"];
    end
    if any(ismember(ops,["bandSolve"]))
        lines = [lines
        "    if op == ""bandSolve"":"
        "        z = [v*w for v,w in zip(x,a)]"
        "        for i in range(p):"
        "            if i>=2:"
        "                z[i] -= b[2*p+i]*z[i-2]"
        "            if i:"
        "                z[i] -= b[p+i]*z[i-1]"
        "            z[i] /= b[i]"
        "        for i in reversed(range(p)):"
        "            if i+2<p:"
        "                z[i] -= b[2*p+i+2]*z[i+2]"
        "            if i+1<p:"
        "                z[i] -= b[p+i+1]*z[i+1]"
        "            z[i] /= b[i]"
        "        return z"];
    end
    if any(ismember(ops,["impute"]))
        lines = [lines
        "    if op == ""impute"":"
        "        return [s if math.isnan(v) else v for v,s in zip(x,a)]"];
    end
    if any(ismember(ops,["kernel"]))
        lines = [lines
        "    if op == ""kernel"":"
        "        kind, width, degree, offset, count, classes = a[:6]"
        "        votes = [0]*classes"
        "        tie = [0.0]*classes"
        "        result = []"
        "        start = 0"
        "        for j in range(count):"
        "            n, bias, mu, gain, left, right = a[6+6*j:12+6*j]"
        "            terms = []"
        "            for _ in range(n):"
        "                if kind==2:"
        "                    dist = 0.0"
        "                    for i,v in enumerate(x):"
        "                        d = (v-b[start+i])/width"
        "                        if not math.isfinite(d):"
        "                            d = v/width-b[start+i]/width"
        "                        dist += d*d"
        "                    value = math.exp(-0.5*dist)"
        "                else:"
        "                    value = math.fsum(v*b[start+i] for i,v in enumerate(x))"
        "                    if kind==3:"
        "                        value = (value/(width*width)+offset)**degree"
        "                    elif kind==4:"
        "                        value = math.tanh(value/(width*width)+offset)"
        "                terms.append(value*b[start+p])"
        "                start += p+1"
        "            margin = math.fsum(terms)+bias"
        "            if not math.isfinite(margin):"
        "                raise ValueError(""Nonfinite support vector margin"")"
        "            if classes:"
        "                votes[left if margin>=0 else right] += 1"
        "                fraction = margin/(1+abs(margin))"
        "                tie[left] += fraction"
        "                tie[right] -= fraction"
        "            else:"
        "                result.append(mu+gain*margin)"
        "        if classes:"
        "            return [v+t/(3*count) for v,t in zip(votes,tie)]"
        "        return result"];
    end
    if any(ismember(ops,["adaptive"]))
        lines = [lines
        "    if op == ""adaptive"":"
        "        kind, iterations, option = a"
        "        w = [1.0]*p"
        "        for iteration in range(iterations):"
        "            l = [0.0]*(3*p)"
        "            for i in range(p):"
        "                diag = b[i]+w[i]"
        "                sub = b[p+i]"
        "                if i>=2:"
        "                    v = b[2*p+i]/l[i-2]"
        "                    l[2*p+i] = v"
        "                    diag -= v*v"
        "                    sub -= v*l[p+i-1]"
        "                if i:"
        "                    v = sub/l[i-1]"
        "                    l[p+i] = v"
        "                    diag -= v*v"
        "                if not diag>0:"
        "                    raise ValueError(""Singular adaptive baseline"")"
        "                l[i] = math.sqrt(diag)"
        "            base = _row_step(x, ""bandSolve"", w, l)"
        "            r = [u-v for u,v in zip(x,base)]"
        "            neg = [v for v in r if v<0]"
        "            if kind==1:"
        "                fresh = [1-option if v<0 else option for v in r]"
        "                if w==fresh:"
        "                    break"
        "            elif kind==2:"
        "                total = -math.fsum(neg)"
        "                if not neg or total<.001*math.fsum(map(abs,x)):"
        "                    break"
        "                fresh = [math.exp(-iteration*v/total) if v<0 else 0 for v in r]"
        "                fresh[0] = fresh[-1] = math.exp(-iteration*min(neg)/total)"
        "            else:"
        "                if not neg:"
        "                    break"
        "                c = mean(neg)"
        "                s = math.sqrt(math.fsum((v-c)**2 for v in neg)/len(neg))"
        "                if not s:"
        "                    break"
        "                fresh = [1/(1+math.exp(min(709,max(-709,2*(v-(2*s-c))/s)))) for v in r]"
        "                if math.fsum((v-u)**2 for v,u in zip(fresh,w))<option**2*math.fsum(u*u for u in w):"
        "                    break"
        "            w = fresh"
        "        return r"];
    end
    if any(ismember(ops,["eisc"]))
        lines = [lines
        "    if op == ""eisc"":"
        "        rank, n = a"
        "        original = b[:p]"
        "        z = x[:]"
        "        for j in range(rank):"
        "            idx = (j+2)*p"
        "            coeff = math.fsum(x[i]*b[idx+i] for i in range(p))"
        "            for i in range(p):"
        "                z[i] -= coeff*b[idx+i]"
        "        e = math.fsum(v*v for v in z)"
        "        if not e or e<=p*math.ldexp(1.0,max(-1074,math.frexp(e)[1]-53)):"
        "            raise ValueError(""Undefined EISC scale"")"
        "        slope = math.fsum(v*b[p+i] for i,v in enumerate(z))/e"
        "        y = [slope*v for v in x]"
        "        r = [u-v for u,v in zip(original,y)]"
        "        for j in range(n):"
        "            start = (rank+j+2)*p"
        "            coeff = math.fsum(v*b[start+i] for i,v in enumerate(r))"
        "            for i in range(p):"
        "                y[i] += coeff*b[start+n*p+i]"
        "        return y"];
    end
    if any(ismember(ops,["bands"]))
        lines = [lines
        "    if op == ""bands"":"
        "        count, correct = a[:2]"
        "        out = []"
        "        start = 0"
        "        for _ in range(count):"
        "            n = b[start]"
        "            start += 1"
        "            axis, values = [], []"
        "            for i in range(n):"
        "                coord, lo, hi, f = b[start:start+4]"
        "                axis.append(coord)"
        "                values.append(x[lo]+(x[hi]-x[lo])*f)"
        "                start += 4"
        "            peak = max(map(abs,values))"
        "            tol = 8*math.ldexp(1.0,max(-1074, math.frexp(peak)[1]-53)) if peak else 0"
        "            if correct:"
        "                delta = values[-1]-values[0]"
        "                values = [v-values[0]-delta*((t-axis[0])/(axis[-1]-axis[0])) for t,v in zip(axis,values)]"
        "                values[0] = values[-1] = 0"
        "            top = max(values)"
        "            for measure in a[2:]:"
        "                if measure==1:"
        "                    out.append(math.fsum((v+u)*(t-s)/2 for v,u,t,s in zip(values[1:],values,axis[1:],axis)))"
        "                elif measure==2:"
        "                    out.append(top)"
        "                else:"
        "                    best = [j for j,v in enumerate(values) if top-v<=tol]"
        "                    if len(best)==n or len(best)!=best[-1]-best[0]+1:"
        "                        raise ValueError(""Undefined band peak"")"
        "                    out.append((axis[best[0]]+axis[best[-1]])/2)"
        "        return out"];
    end
    if any(ismember(ops,["wavelet"]))
        lines = [lines
        "    if op == ""wavelet"":"
        "        levels, symmetric, by_level, soft, visu = a"
        "        g = [v if i%2==0 else -v for i,v in enumerate(reversed(b))]"
        "        z = x+x[::-1] if symmetric else x[:]"
        "        saved = []"
        "        for level in range(levels):"
        "            size = len(z)"
        "            if size%2:"
        "                z.append(z[-1])"
        "            n = len(z)//2"
        "            def convolve(f):"
        "                v = [0.0]*n"
        "                for j,weight in enumerate(f):"
        "                    for i in range(n):"
        "                        v[i] += weight*z[(2*i+j)%(2*n)]"
        "                return v"
        "            d = convolve(g)"
        "            z = convolve(b)"
        "            if level==0 or by_level:"
        "                sigma = med(list(map(abs,d)))/0.6744897501960817"
        "            t = sigma*math.sqrt(2*math.log(p))"
        "            if sigma>0 and not visu:"
        "                sq = sorted((v/sigma)**2 for v in d)"
        "                limit = math.sqrt(2*math.log(n))"
        "                if (math.fsum(sq)-n)/n>=math.log2(n)**1.5/math.sqrt(n):"
        "                    risk, total = math.inf, 0.0"
        "                    for k,v in enumerate(sq,1):"
        "                        total += v"
        "                        value = (n-2*k+total+(n-k)*v)/n"
        "                        if value<risk:"
        "                            risk, limit = value, min(math.sqrt(v),math.sqrt(2*math.log(n)))"
        "                t = sigma*limit"
        "            d = [math.copysign(max(abs(v)-t,0),v) if soft else (v if abs(v)>t else 0) for v in d]"
        "            saved.append((size,d))"
        "        for size,d in reversed(saved):"
        "            n = len(z)"
        "            v = [0.0]*(2*n)"
        "            for k,(lo,hi) in enumerate(zip(b,g)):"
        "                for i in range(n):"
        "                    j = (2*i+k)%(2*n)"
        "                    v[j] = v[j]+lo*z[i]+hi*d[i]"
        "            z = v[:size]"
        "        return z[:p]"];
    end
    if any(ismember(ops,["polynomial"]))
        lines = [lines
        "    if op == ""polynomial"":"
        "        m, cycles, setting, background, positive, remove = a"
        "        weights = [1.0]*p"
        "        work = x[:]"
        "        previous = math.inf"
        "        ref = b[m*p:]"
        "        def inner(u,v):"
        "            return math.fsum(s*t*w for s,t,w in zip(u,v,weights))"
        "        for iteration in range(cycles):"
        "            basis = []"
        "            for j in range(m):"
        "                v = b[j*p:(j+1)*p]"
        "                for _ in range(2):"
        "                    for q in basis:"
        "                        proj = inner(v,q)"
        "                        v = [s-proj*t for s,t in zip(v,q)]"
        "                norm = math.sqrt(inner(v,v))"
        "                if norm<=p*2.220446049250313e-16:"
        "                    raise ValueError(""Rank deficient weighted baseline"")"
        "                basis.append(scaled(v,norm))"
        "            def project(u):"
        "                out = [0.0]*p"
        "                for q in basis:"
        "                    c = inner(u,q)"
        "                    out = [s+c*t for s,t in zip(out,q)]"
        "                return out"
        "            base = project(work)"
        "            residual = [u-v for u,v in zip(work,base)]"
        "            if background:"
        "                ref_base = project(ref)"
        "                cut = [u-v for u,v in zip(ref,ref_base)]"
        "                denom = inner(cut,cut)"
        "                if denom <= (p*2.220446049250313e-16)**2*inner(ref,ref):"
        "                    raise ValueError(""Unresolved background"")"
        "                alpha = inner(cut,residual)/denom"
        "                if positive:"
        "                    alpha = max(alpha,0)"
        "                v = [u-alpha*t for u,t in zip(work,ref)]"
        "                base = [u-alpha*t for u,t in zip(base,ref_base)]"
        "                r = [u-z for u,z in zip(v,base)]"
        "                guard = 1e-10*max(map(abs,x))"
        "                fresh = [setting if s>guard else 1-setting for s in r]"
        "                if fresh==weights:"
        "                    break"
        "                weights = fresh"
        "            else:"
        "                r = [v for v,w in zip(residual,weights) if w]"
        "                center = mean(r)"
        "                sd = math.sqrt(math.fsum((v-center)**2 for v in r)/(len(r)-1))"
        "                if iteration==0:"
        "                    fresh = [float(v<=t+sd) for v,t in zip(work,base)]"
        "                    if sum(fresh)>m:"
        "                        weights = fresh"
        "                work = [min(v,t+sd) if w else v for v,t,w in zip(work,base,weights)]"
        "                if sd==0 or abs(sd-previous)/sd<setting:"
        "                    break"
        "                previous = sd"
        "        if background:"
        "            return r if remove else v"
        "        return [v-t for v,t in zip(x,base)]"];
    end
    if any(ops=="beads")
        lines = [lines; pythonBeads()];
    end
    if any(ismember(ops,["fixed"]))
        lines = [lines
        "    if op == ""fixed"":"
        "        n = len(b)//2"
        "        return [math.fsum(x[b[i]]*b[n+i] for i in range(a[j],a[j+1])) for j in range(p)]"];
    end
    lines = [lines
        "    raise ValueError(""Unknown fitted operation"")"];
end

function lines = javaRows(ops)
    lines = [
        "    private static double median(double[] z) {"
        "        java.util.Arrays.sort(z);"
        "        int m = z.length/2;"
        "        return z.length%2==1 ? z[m] : z[m-1]/2+z[m]/2;"
        "    }"
        ""
        "    private static double average(double[] x) {"
        "        double sum=0, c=0;"
        "        for (double u : x) {"
        "            double v=u/x.length, next=sum+v;"
        "            c += Math.abs(sum)>=Math.abs(v) ? (sum-next)+v : (v-next)+sum;"
        "            sum=next;"
        "        }"
        "        return sum+c;"
        "    }"
        ""
        "    private static double[] divide(double[] x,double f) {"
        "        if (f==0 || !Double.isFinite(f)) throw new IllegalArgumentException(""Invalid spectrum divisor"");"
        "        for (int i=0;i<x.length;i++) x[i]/=f;"
        "        return x;"
        "    }"
        ""
        "    private static double peak(double[] x) {"
        "        double m=0;"
        "        for (double u:x) m=Math.max(m,Math.abs(u));"
        "        return m;"
        "    }"
        ""
        "    private static double inner(double[] x,double[] y,double[] w) {"
        "        double sum=0,c=0;"
        "        for(int i=0;i<w.length;i++) {"
        "            double v=x[i]*y[i]*w[i], next=sum+v;"
        "            c+=Math.abs(sum)>=Math.abs(v)?(sum-next)+v:(v-next)+sum;"
        "            sum=next;"
        "        }"
        "        return sum+c;"
        "    }"
        ""
        "    private static double[] project(double[] x,double[][] basis,double[] w) {"
        "        double[] y=new double[w.length];"
        "        for(double[] q:basis) {"
        "            double v=inner(x,q,w);"
        "            for(int i=0;i<w.length;i++) y[i]+=v*q[i];"
        "        }"
        "        return y;"
        "    }"
        "    private static double[] rowStep(double[] x,String op,double[] a,double[] b) {"
        "        int p=x.length;"
        "        double[] y=new double[p];"
        "        switch(op) {"];
    if any(ismember(ops,["subtractMean"]))
        lines = [lines
        "        case ""subtractMean"": {"
        "            double c=average(select(x,a));"
        "            for(int i=0;i<p;i++) y[i]=x[i]-c;"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["subtractLine"]))
        lines = [lines
        "        case ""subtractLine"":"
        "            for(int i=1;i<p-1;i++) y[i]=x[i]-(x[0]+(x[p-1]-x[0])*a[i]);"
        "            return y;"];
    end
    if any(ismember(ops,["clip"]))
        lines = [lines
        "        case ""clip"":"
        "            for(int i=0;i<p;i++) y[i]=a[0]!=0?Math.max(x[i],0):Math.abs(x[i]);"
        "            return y;"];
    end
    if any(ismember(ops,["minmax"]))
        lines = [lines
        "        case ""minmax"":"
        "            for(int i=0;i<p;i++) {"
        "                y[i]=x[i]*b[i]+b[p+i];"
        "                if(a[0]!=0) y[i]=Math.min(a[2],Math.max(a[1],y[i]));"
        "            }"
        "            return y;"];
    end
    if any(ismember(ops,["range"]))
        lines = [lines
        "        case ""range"": {"
        "            if(a[0]!=0 && flat(x)) throw new IllegalArgumentException(""Flat spectrum"");"
        "            double lo=x[0], hi=x[0];"
        "            for(double v:x) {lo=Math.min(lo,v); hi=Math.max(hi,v);}"
        "            if(a[0]==0) lo=0;"
        "            for(int i=0;i<p;i++) y[i]=x[i]-lo;"
        "            return divide(y,hi-lo);"
        "        }"];
    end
    if any(ismember(ops,["vector"]))
        lines = [lines
        "        case ""vector"": {"
        "            double s=0;"
        "            y=divide(x.clone(),peak(x));"
        "            for(double v:y) s+=Math.pow(Math.abs(v),a[0]);"
        "            return divide(y,Math.pow(s,1/a[0]));"
        "        }"];
    end
    if any(ismember(ops,["divide"]))
        lines = [lines
        "        case ""divide"":"
        "            for(int i=0;i<p;i++) y[i]=x[i]/a[i];"
        "            return y;"];
    end
    if any(ismember(ops,["poisson"]))
        lines = [lines
        "        case ""poisson"": {"
        "            double s=Math.hypot(Math.sqrt(Math.abs(average(x))),Math.sqrt(a[0]));"
        "            return divide(x.clone(),s==0?1:s);"
        "        }"];
    end
    if any(ismember(ops,["center"]))
        lines = [lines
        "        case ""center"": {"
        "            double[] band=select(x,a);"
        "            if(flat(band)) {"
        "                if(b[1]!=0) throw new IllegalArgumentException(""Flat normalization interval"");"
        "                return y;"
        "            }"
        "            double c=average(band), m=0;"
        "            for(double v:band) m=Math.max(m,Math.abs(v-c));"
        "            for(int i=0;i<p;i++) y[i]=(x[i]-c)/m;"
        "            band=select(y,a);"
        "            return divide(y,Math.sqrt(dot(band,0,band,0,band.length)/(b[0]!=0?band.length-1:1)));"
        "        }"];
    end
    if any(ismember(ops,["pqn"]))
        lines = [lines
        "        case ""pqn"": {"
        "            double[] v=select(x,a);"
        "            for(int i=0;i<v.length;i++) v[i]/=b[i];"
        "            double f=median(v);"
        "            if(f<=0) throw new IllegalArgumentException(""Nonpositive PQN dilution"");"
        "            return divide(x.clone(),f);"
        "        }"];
    end
    if any(ismember(ops,["rnv"]))
        lines = [lines
        "        case ""rnv"": {"
        "            double[] z=x.clone();"
        "            java.util.Arrays.sort(z);"
        "            double pos=1+(p-1)*a[0]/100, f=pos-Math.floor(pos);"
        "            double lo=z[(int)Math.floor(pos)-1], hi=z[(int)Math.ceil(pos)-1];"
        "            double cut=f<0.5?lo+f*(hi-lo):hi-(1-f)*(hi-lo);"
        "            int k=0;"
        "            while(k<p && z[k]<=cut) k++;"
        "            double center=average(java.util.Arrays.copyOf(z,k));"
        "            for(int i=0;i<k;i++) z[i]-=center;"
        "            for(int i=0;i<p;i++) y[i]=x[i]-cut;"
        "            return divide(y,Math.sqrt(dot(z,0,z,0,k)/k)+a[1]);"
        "        }"];
    end
    if any(ismember(ops,["factor"]))
        lines = [lines
        "        case ""factor"": {"
        "            double f=dot(x,0,a,0,p);"
        "            if(b[0]<0 && f<=0) throw new IllegalArgumentException(""Nonpositive optical path length"");"
        "            if(b[0]>=0 && Math.abs(f)<=p*Math.ulp(peak(x))*b[0]) return x;"
        "            return divide(x.clone(),f);"
        "        }"];
    end
    if any(ismember(ops,["reference"]))
        lines = [lines
        "        case ""reference"": {"
        "            double f=b.length>0?dot(x,0,b,0,p):1;"
        "            for(int i=0;i<p;i++) y[i]=x[i]-f*a[i];"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["intensity"]))
        lines = [lines
        "        case ""intensity"":"
        "            for(int i=0;i<p;i++) {"
        "                double v=x[i];"
        "                if(a[0]==1) y[i]=Math.pow(10,-v);"
        "                else if(a[0]==2) y[i]=-Math.log10(v);"
        "                else if(a[0]==3 && v>0) y[i]=(1-v)*(1-v)/(2*v);"
        "                else if(a[0]==4 && v>=0) y[i]=1+v-Math.sqrt((1+v)*(1+v)-1);"
        "                else throw new IllegalArgumentException(""Invalid intensity"");"
        "            }"
        "            return y;"];
    end
    if any(ismember(ops,["median"]))
        lines = [lines
        "        case ""median"": {"
        "            double[] pad=new double[a.length];"
        "            for(int i=0;i<a.length;i++) if(a[i]>=0) pad[i]=x[(int)a[i]];"
        "            for(int i=0;i<p;i++) y[i]=median(java.util.Arrays.copyOfRange(pad,i,i+(int)b[0]));"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["hampel"]))
        lines = [lines
        "        case ""hampel"":"
        "            for(int i=0;i<p;i++) {"
        "                double[] z=java.util.Arrays.copyOfRange(x,Math.max(0,i-(int)a[0]),Math.min(p,i+(int)a[0]+1));"
        "                double m=median(z);"
        "                for(int j=0;j<z.length;j++) z[j]=Math.abs(z[j]-m);"
        "                double sigma=1.482602218505602*median(z);"
        "                y[i]=Math.abs(x[i]-m)>Math.max(a[2],a[1]*sigma)?m:x[i];"
        "            }"
        "            return y;"];
    end
    if any(ismember(ops,["topHat"]))
        lines = [lines
        "        case ""topHat"": {"
        "            double[] z=x;"
        "            for(int pass=0;pass<(a[1]!=0?3:2);pass++) {"
        "                y=new double[p];"
        "                for(int i=0;i<p;i++) {"
        "                    int start=Math.max(0,i-(int)a[0]), end=Math.min(p,i+(int)a[0]+1);"
        "                    y[i]=pass==2?average(java.util.Arrays.copyOfRange(z,start,end)):z[start];"
        "                    for(int j=start+1;j<end && pass!=2;j++)"
        "                        y[i]=pass==0?Math.min(y[i],z[j]):Math.max(y[i],z[j]);"
        "                }"
        "                z=y;"
        "            }"
        "            for(int i=0;i<p;i++) y[i]=x[i]-z[i];"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["snip"]))
        lines = [lines
        "        case ""snip"": {"
        "            double[] z=x.clone();"
        "            if(a[2]!=0) for(int i=0;i<p;i++) z[i]=Math.log(Math.log(Math.sqrt(x[i]+1)+1)+1);"
        "            double[] start=z;"
        "            int last=Math.min((int)a[0],(p-1)/2);"
        "            for(int j=1;j<=last;j++) {"
        "                int w=a[1]!=0?last-j+1:j;"
        "                y=z.clone();"
        "                for(int i=w;i<p-w;i++) y[i]=Math.min(z[i],(z[i-w]+z[i+w])/2);"
        "                z=y;"
        "            }"
        "            for(int i=0;i<p;i++) {"
        "                double v=z[i];"
        "                if(v==start[i]) v=x[i];"
        "                else if(a[2]!=0) {double u=Math.exp(Math.exp(v)-1)-1; v=Math.min(x[i],u*u-1);}"
        "                y[i]=x[i]-v;"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["hull"]))
        lines = [lines
        "        case ""hull"": {"
        "            int[] hull=new int[p];"
        "            int d=0;"
        "            for(int i=0;i<p;i++) {"
        "                while(d>=2) {"
        "                    int l=hull[d-2],r=hull[d-1];"
        "                    if((r-l)*(x[i]-x[l])-(x[r]-x[l])*(i-l)>0) break;"
        "                    d--;"
        "                }"
        "                hull[d++]=i;"
        "            }"
        "            for(int k=1;k<d;k++) {"
        "                int l=hull[k-1],r=hull[k];"
        "                for(int i=l+1;i<r;i++) y[i]=x[i]-(x[l]+(x[r]-x[l])*((double)(i-l)/(r-l)));"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["project","sequential","vsn"]))
        lines = [lines
        "        case ""project"":"
        "        case ""sequential"":"
        "        case ""vsn"": {"
        "            int m=b.length/(2*p);"
        "            double[] z=new double[p];"
        "            boolean vsn=op.equals(""vsn"");"
        "            double max=peak(x);"
        "            for(int i=0;i<p;i++) z[i]=vsn?x[i]/(max==0?1:max):x[i]-a[i];"
        "            y=z.clone();"
        "            for(int j=0;j<m;j++) {"
        "                double score=dot(op.equals(""sequential"")?y:z,0,b,j*p,p);"
        "                for(int i=0;i<p;i++) y[i]-=score*b[(m+j)*p+i];"
        "            }"
        "            if(vsn) {"
        "                for(int i=0;i<p;i++) z[i]=a[i]*y[i];"
        "                double c=average(z);"
        "                for(int i=0;i<p;i++) z[i]-=c;"
        "                double s=Math.sqrt(dot(z,0,z,0,p)/(p-1));"
        "                if(s<=8*p*Math.ulp(1.0)*peak(java.util.Arrays.copyOf(a,p))) {"
        "                    if(a[p]!=0) throw new IllegalArgumentException(""Unresolved VSN spread"");"
        "                    return new double[p];"
        "                }"
        "                return divide(y,s);"
        "            }"
        "            if(a[p]==0) for(int i=0;i<p;i++) y[i]+=a[i];"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["sinc"]))
        lines = [lines
        "        case ""sinc"": {"
        "            int h=a.length/2;"
        "            double[] z=new double[p+2*h];"
        "            if(b.length>0) {"
        "                for(int i=0;i<b.length;i++) if(b[i]>=0) z[i]=x[(int)b[i]];"
        "            } else if(p==1) java.util.Arrays.fill(z,x[0]);"
        "            else {"
        "                System.arraycopy(x,0,z,h,p);"
        "                for(int i=1;i<=h;i++) {"
        "                    z[h-i]=x[0]-i*(x[1]-x[0]);"
        "                    z[p+h-1+i]=x[p-1]+i*(x[p-1]-x[p-2]);"
        "                }"
        "            }"
        "            for(int i=0;i<p;i++) y[i]=dot(z,i,a,0,a.length);"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["fiber"]))
        lines = [lines
        "        case ""fiber"": {"
        "            int m=a.length-1;"
        "            for(int start=0;start<p;start+=m) {"
        "                double[] z=new double[m];"
        "                for(int i=0;i<m;i++) z[i]=x[(int)b[start+i]]/a[i];"
        "                double c=a[m]==1?average(z):a[m]==2?median(z.clone()):0;"
        "                for(int i=0;i<m;i++) y[(int)b[start+i]]=z[i]-c;"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["bandSolve"]))
        lines = [lines
        "        case ""bandSolve"": {"
        "            for(int i=0;i<p;i++) {"
        "                y[i]=x[i]*a[i];"
        "                if(i>=2) y[i]-=b[2*p+i]*y[i-2];"
        "                if(i>0) y[i]-=b[p+i]*y[i-1];"
        "                y[i]/=b[i];"
        "            }"
        "            for(int i=p-1;i>=0;i--) {"
        "                if(i+2<p) y[i]-=b[2*p+i+2]*y[i+2];"
        "                if(i+1<p) y[i]-=b[p+i+1]*y[i+1];"
        "                y[i]/=b[i];"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["impute"]))
        lines = [lines
        "        case ""impute"":"
        "            for(int i=0;i<p;i++) y[i]=Double.isNaN(x[i])?a[i]:x[i];"
        "            return y;"];
    end
    if any(ismember(ops,["kernel"]))
        lines = [lines
        "        case ""kernel"": {"
        "            int kind=(int)a[0], count=(int)a[4], classes=(int)a[5], start=0;"
        "            double width=a[1], degree=a[2], offset=a[3];"
        "            double[] result=new double[classes>0?classes:count], tie=new double[classes];"
        "            for(int j=0;j<count;j++) {"
        "                int cfg=6+6*j, n=(int)a[cfg];"
        "                double sum=0, c=0;"
        "                for(int k=0;k<n;k++) {"
        "                    double value;"
        "                    if(kind==2) {"
        "                        double dist=0;"
        "                        for(int i=0;i<p;i++) {"
        "                            double d=(x[i]-b[start+i])/width;"
        "                            if(!Double.isFinite(d)) d=x[i]/width-b[start+i]/width;"
        "                            dist+=d*d;"
        "                        }"
        "                        value=Math.exp(-0.5*dist);"
        "                    } else {"
        "                        value=dot(x,0,b,start,p);"
        "                        if(kind==3) value=Math.pow(value/(width*width)+offset,degree);"
        "                        if(kind==4) value=Math.tanh(value/(width*width)+offset);"
        "                    }"
        "                    double v=value*b[start+p], next=sum+v;"
        "                    c+=Math.abs(sum)>=Math.abs(v)?(sum-next)+v:(v-next)+sum;"
        "                    sum=next;"
        "                    start+=p+1;"
        "                }"
        "                double margin=sum+c+a[cfg+1];"
        "                if(!Double.isFinite(margin)) throw new IllegalArgumentException(""Invalid SVM margin"");"
        "                if(classes>0) {"
        "                    int left=(int)a[cfg+4],right=(int)a[cfg+5];"
        "                    result[margin>=0?left:right]++;"
        "                    double t=margin/(1+Math.abs(margin));"
        "                    tie[left]+=t;"
        "                    tie[right]-=t;"
        "                } else result[j]=a[cfg+2]+a[cfg+3]*margin;"
        "            }"
        "            for(int j=0;j<classes;j++) result[j]+=tie[j]/(3*count);"
        "            return result;"
        "        }"];
    end
    if any(ismember(ops,["adaptive"]))
        lines = [lines
        "        case ""adaptive"": {"
        "            double[] w=new double[p];"
        "            java.util.Arrays.fill(w,1.0);"
        "            for(int iter=0;iter<a[1];iter++) {"
        "                double[] l=new double[3*p];"
        "                for(int i=0;i<p;i++) {"
        "                    double diag=b[i]+w[i], sub=b[p+i];"
        "                    if(i>=2) {"
        "                        double v=b[2*p+i]/l[i-2];"
        "                        l[2*p+i]=v; diag-=v*v; sub-=v*l[p+i-1];"
        "                    }"
        "                    if(i>0) {"
        "                        double v=sub/l[i-1];"
        "                        l[p+i]=v; diag-=v*v;"
        "                    }"
        "                    if(!(diag>0)) throw new IllegalArgumentException(""Singular adaptive baseline"");"
        "                    l[i]=Math.sqrt(diag);"
        "                }"
        "                double[] z=rowStep(x,""bandSolve"",w,l), fresh=new double[p];"
        "                double sum=0, energy=0, smallest=0;"
        "                int count=0;"
        "                for(int i=0;i<p;i++) {"
        "                    y[i]=x[i]-z[i]; energy+=Math.abs(x[i]);"
        "                    if(y[i]<0) {sum-=y[i]; count++; smallest=Math.min(smallest,y[i]);}"
        "                }"
        "                if(a[0]==1) {"
        "                    for(int i=0;i<p;i++) fresh[i]=y[i]<0?1-a[2]:a[2];"
        "                    if(java.util.Arrays.equals(w,fresh)) break;"
        "                } else if(a[0]==2) {"
        "                    if(count==0 || sum<0.001*energy) break;"
        "                    for(int i=0;i<p;i++) if(y[i]<0) fresh[i]=Math.exp(-iter*y[i]/sum);"
        "                    fresh[0]=fresh[p-1]=Math.exp(-iter*smallest/sum);"
        "                } else {"
        "                    if(count==0) break;"
        "                    double c=-sum/count,s=0,change=0,norm=0;"
        "                    for(double v:y) if(v<0) s+=(v-c)*(v-c);"
        "                    s=Math.sqrt(s/count);"
        "                    if(s==0) break;"
        "                    for(int i=0;i<p;i++) {"
        "                        fresh[i]=1/(1+Math.exp(Math.min(709,Math.max(-709,2*(y[i]-(2*s-c))/s))));"
        "                        change+=(fresh[i]-w[i])*(fresh[i]-w[i]);"
        "                        norm+=w[i]*w[i];"
        "                    }"
        "                    if(change<a[2]*a[2]*norm) break;"
        "                }"
        "                w=fresh;"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["eisc"]))
        lines = [lines
        "        case ""eisc"": {"
        "            int rank=(int)a[0], n=(int)a[1];"
        "            double[] z=x.clone();"
        "            for(int j=0;j<rank;j++) {"
        "                int start=(j+2)*p;"
        "                double coeff=dot(x,0,b,start,p);"
        "                for(int i=0;i<p;i++) z[i]-=coeff*b[start+i];"
        "            }"
        "            double energy=dot(z,0,z,0,p);"
        "            if(!(energy>p*Math.ulp(energy))) throw new IllegalArgumentException(""Undefined EISC scale"");"
        "            double slope=dot(z,0,b,p,p)/energy;"
        "            for(int i=0;i<p;i++) {y[i]=slope*x[i]; z[i]=b[i]-y[i];}"
        "            for(int j=0;j<n;j++) {"
        "                int start=(rank+j+2)*p;"
        "                double coeff=dot(z,0,b,start,p);"
        "                for(int i=0;i<p;i++) y[i]+=coeff*b[start+n*p+i];"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ismember(ops,["bands"]))
        lines = [lines
        "        case ""bands"": {"
        "            int start=0, pos=0;"
        "            double[] out=new double[(int)a[0]*(a.length-2)];"
        "            for(int k=0;k<a[0];k++) {"
        "                int n=(int)b[start++];"
        "                double[] axis=new double[n],v=new double[n];"
        "                for(int i=0;i<n;i++) {"
        "                    axis[i]=b[start++];"
        "                    int lo=(int)b[start++],hi=(int)b[start++];"
        "                    v[i]=x[lo]+(x[hi]-x[lo])*b[start++];"
        "                }"
        "                double tol=8*Math.ulp(peak(v));"
        "                if(a[1]!=0) {"
        "                    double delta=v[n-1]-v[0], offset=v[0];"
        "                    for(int i=0;i<n;i++) v[i]=v[i]-offset-delta*((axis[i]-axis[0])/(axis[n-1]-axis[0]));"
        "                    v[0]=v[n-1]=0;"
        "                }"
        "                double top=v[0],area=0;"
        "                for(int i=1;i<n;i++) {"
        "                    top=Math.max(top,v[i]);"
        "                    area+=(v[i]+v[i-1])*(axis[i]-axis[i-1])/2;"
        "                }"
        "                for(int t=2;t<a.length;t++) {"
        "                    if(a[t]==1) out[pos++]=area;"
        "                    else if(a[t]==2) out[pos++]=top;"
        "                    else {"
        "                        int first=n,last=-1,peaks=0;"
        "                        for(int i=0;i<n;i++) if(top-v[i]<=tol) {"
        "                            first=Math.min(first,i); last=i; peaks++;"
        "                        }"
        "                        if(peaks==n || peaks!=last-first+1) throw new IllegalArgumentException(""Undefined band peak"");"
        "                        out[pos++]=(axis[first]+axis[last])/2;"
        "                    }"
        "                }"
        "            }"
        "            return out;"
        "        }"];
    end
    if any(ismember(ops,["wavelet"]))
        lines = [lines
        "        case ""wavelet"": {"
        "            int levels=(int)a[0];"
        "            double[] z=java.util.Arrays.copyOf(x,a[1]!=0?2*p:p);"
        "            if(a[1]!=0) for(int i=0;i<p;i++) z[2*p-i-1]=x[i];"
        "            double[] g=new double[b.length];"
        "            for(int i=0;i<g.length;i++) g[i]=(i%2==0?1:-1)*b[g.length-1-i];"
        "            int[] size=new int[levels];"
        "            double[][] detail=new double[levels][];"
        "            double sigma=0;"
        "            for(int level=0;level<levels;level++) {"
        "                size[level]=z.length;"
        "                int n=(z.length+1)/2;"
        "                double[] low=new double[n],d=new double[n];"
        "                for(int k=0;k<b.length;k++) for(int i=0;i<n;i++) {"
        "                    double v=z[Math.min(z.length-1,(2*i+k)%(2*n))];"
        "                    low[i]+=b[k]*v; d[i]+=g[k]*v;"
        "                }"
        "                z=low;"
        "                double[] sq=new double[n];"
        "                if(level==0 || a[2]!=0) {"
        "                    for(int i=0;i<n;i++) sq[i]=Math.abs(d[i]);"
        "                    sigma=median(sq)/0.6744897501960817;"
        "                }"
        "                double t=sigma*Math.sqrt(2*Math.log(p));"
        "                if(sigma>0 && a[4]==0) {"
        "                    double energy=0,univ=Math.sqrt(2*Math.log(n)),limit=univ;"
        "                    for(int i=0;i<n;i++) {double v=d[i]/sigma; sq[i]=v*v; energy+=sq[i];}"
        "                    if((energy-n)/n>=Math.pow(Math.log(n)/Math.log(2),1.5)/Math.sqrt(n)) {"
        "                        java.util.Arrays.sort(sq);"
        "                        double best=Double.POSITIVE_INFINITY,sum=0;"
        "                        for(int k=1;k<=n;k++) {"
        "                            sum+=sq[k-1];"
        "                            double risk=(n-2*k+sum+(n-k)*sq[k-1])/n;"
        "                            if(risk<best) {best=risk; limit=Math.min(Math.sqrt(sq[k-1]),univ);}"
        "                        }"
        "                    }"
        "                    t=sigma*limit;"
        "                }"
        "                for(int i=0;i<n;i++) d[i]=a[3]!=0?Math.copySign(Math.max(0,Math.abs(d[i])-t),d[i]):(Math.abs(d[i])>t?d[i]:0);"
        "                detail[level]=d;"
        "            }"
        "            for(int level=levels-1;level>=0;level--) {"
        "                double[] v=new double[2*z.length];"
        "                for(int k=0;k<b.length;k++) for(int i=0;i<z.length;i++) {"
        "                    int idx=(2*i+k)%v.length;"
        "                    v[idx]=v[idx]+b[k]*z[i]+g[k]*detail[level][i];"
        "                }"
        "                z=java.util.Arrays.copyOf(v,size[level]);"
        "            }"
        "            return java.util.Arrays.copyOf(z,p);"
        "        }"];
    end
    if any(ismember(ops,["polynomial"]))
        lines = [lines
        "        case ""polynomial"": {"
        "            int m=(int)a[0];"
        "            double[] w=new double[p],work=x.clone(),ref=java.util.Arrays.copyOfRange(b,m*p,b.length);"
        "            java.util.Arrays.fill(w,1.0);"
        "            double previous=Double.POSITIVE_INFINITY;"
        "            for(int pass=0;pass<a[1];pass++) {"
        "                double[][] basis=new double[m][p];"
        "                for(int j=0;j<m;j++) {"
        "                    double[] v=basis[j];"
        "                    System.arraycopy(b,j*p,v,0,p);"
        "                    for(int rep=0;rep<2;rep++) for(int k=0;k<j;k++) {"
        "                        double factor=inner(v,basis[k],w);"
        "                        for(int i=0;i<p;i++) v[i]-=factor*basis[k][i];"
        "                    }"
        "                    double norm=Math.sqrt(inner(v,v,w));"
        "                    if(norm<=p*Math.ulp(1.0)) throw new IllegalArgumentException(""Rank deficient weighted baseline"");"
        "                    divide(v,norm);"
        "                }"
        "                double[] base=project(work,basis,w),r=new double[p];"
        "                for(int i=0;i<p;i++) r[i]=work[i]-base[i];"
        "                if(a[3]!=0) {"
        "                    double[] model=project(ref,basis,w),cut=new double[p],next=new double[p];"
        "                    for(int i=0;i<p;i++) cut[i]=ref[i]-model[i];"
        "                    double energy=inner(cut,cut,w);"
        "                    if(energy<=Math.pow(p*Math.ulp(1.0),2)*inner(ref,ref,w))"
        "                        throw new IllegalArgumentException(""Unresolved background"");"
        "                    double alpha=inner(cut,r,w)/energy,guard=1e-10*peak(x);"
        "                    if(a[4]!=0) alpha=Math.max(0,alpha);"
        "                    for(int i=0;i<p;i++) {"
        "                        double v=x[i]-alpha*ref[i],u=v-(base[i]-alpha*model[i]);"
        "                        y[i]=a[5]!=0?u:v;"
        "                        next[i]=u>guard?a[2]:1-a[2];"
        "                    }"
        "                    if(java.util.Arrays.equals(w,next)) break;"
        "                    w=next;"
        "                } else {"
        "                    int count=0;"
        "                    double[] temp=new double[p];"
        "                    for(int i=0;i<p;i++) {if(w[i]!=0) temp[count++]=r[i]; y[i]=x[i]-base[i];}"
        "                    double c=average(java.util.Arrays.copyOf(temp,count));"
        "                    for(int i=0;i<count;i++) temp[i]-=c;"
        "                    double sd=Math.sqrt(dot(temp,0,temp,0,count)/(count-1));"
        "                    if(pass==0) {"
        "                        count=0;"
        "                        for(int i=0;i<p;i++) {if(work[i]<=base[i]+sd) count++; else w[i]=0;}"
        "                        if(count<=m) java.util.Arrays.fill(w,1.0);"
        "                    }"
        "                    for(int i=0;i<p;i++) if(w[i]!=0) work[i]=Math.min(work[i],base[i]+sd);"
        "                    if(sd==0 || Math.abs(sd-previous)/sd<a[2]) break;"
        "                    previous=sd;"
        "                }"
        "            }"
        "            return y;"
        "        }"];
    end
    if any(ops=="beads")
        lines = [lines; javaBeads()];
    end
    if any(ismember(ops,["fixed"]))
        lines = [lines
        "        case ""fixed"": {"
        "            int n=b.length/2;"
        "            for(int j=0;j<p;j++) {"
        "                double sum=0,c=0;"
        "                for(int i=(int)a[j];i<(int)a[j+1];i++) {"
        "                    double v=x[(int)b[i]]*b[n+i], next=sum+v;"
        "                    c+=Math.abs(sum)>=Math.abs(v)?(sum-next)+v:(v-next)+sum;"
        "                    sum=next;"
        "                }"
        "                y[j]=sum+c;"
        "            }"
        "            return y;"
        "        }"];
    end
    lines = [lines
        "        default: throw new IllegalArgumentException(""Unknown fitted operation"");"
        "        }"
        "    }"];
end

function lines = pythonBeads()
    % The acceptance rule of preprocessing.internal.beadsPCG: a solve whose
    % true residual misses 1e-9 relative still passes at the rounding level
    % of the system, 16*eps*norm(|M|*|x|). mat holds the bands of M.
    lines = [
        "    if op == ""beads"":"
        "        d, pad, iterations, signal, asym, lam, w1, w2 = a[:8]"
        "        c = a[8:]"
        "        y = x[1:pad+1][::-1]+x+x[p-pad-1:p-1][::-1]"
        "        n = len(y)"
        "        def minus(u,v):"
        "            return [s-t for s,t in zip(u,v)]"
        "        def dot(u,v):"
        "            return math.fsum(s*t for s,t in zip(u,v))"
        "        def smooth(v):"
        "            return [math.fsum(c[k-j+d]*v[k] for k in range(max(0,j-d),min(n,j+d+1))) for j in range(n)]"
        "        def solve(l,w,rhs):"
        "            u = list(rhs)"
        "            for i in range(n):"
        "                for j in range(max(0,i-w+1),i):"
        "                    u[i] -= l[i*w+i-j]*u[j]"
        "                u[i] /= l[i*w]"
        "            for i in reversed(range(n)):"
        "                for j in range(i+1,min(n,i+w)):"
        "                    u[i] -= l[j*w+j-i]*u[j]"
        "                u[i] /= l[i*w]"
        "            return u"
        "        def normal(u):"
        "            h = minus(u,smooth(solve(b,d+1,u)))"
        "            return minus(h,solve(b,d+1,smooth(h)))"
        "        rhs = [v-lam*(1-asym)/2 for v in normal(y)]"
        "        norm = math.sqrt(dot(rhs,rhs))"
        "        v = y[:]"
        "        for _ in range(iterations):"
        "            mat = [0.0]*(3*n)"
        "            for i in range(n):"
        "                mat[3*i] = lam*(1+asym)/2/max(abs(v[i]),1e-6)"
        "            for stencil,weight in (([-1,1],w1),([1,-2,1],w2)):"
        "                for i in range(n-len(stencil)+1):"
        "                    diff = math.fsum(u*v[i+j] for j,u in enumerate(stencil))"
        "                    rate = weight/math.sqrt(diff*diff+1e-6)"
        "                    for j,t in enumerate(stencil):"
        "                        for k in range(j+1):"
        "                            mat[3*(i+j)+j-k] += t*rate*stencil[k]"
        "            l = mat[:]"
        "            for i in range(n):"
        "                first = max(0,i-2)"
        "                for j in range(first,i+1):"
        "                    index = 3*i+i-j"
        "                    val = l[index]-math.fsum(l[3*i+i-k]*l[3*j+j-k] for k in range(first,j))"
        "                    l[index] = math.sqrt(val+1) if i==j else val/l[3*j]"
        "            def apply(vec):"
        "                ans = normal(vec)"
        "                for i in range(n):"
        "                    ans[i] += math.fsum(mat[3*max(i,j)+abs(i-j)]*vec[j]"
        "                                         for j in range(max(0,i-2),min(n,i+3)))"
        "                return ans"
        "            r = rhs[:]"
        "            v = [0.0]*n"
        "            if norm==0:"
        "                break"
        "            for k in range(max(64,2*n)):"
        "                z = solve(l,3,r)"
        "                rz = dot(r,z)"
        "                direction = z if k==0 else [u+rz/prev*t for u,t in zip(z,direction)]"
        "                u = apply(direction)"
        "                curvature = dot(direction,u)"
        "                if not (curvature>0 and rz>0):"
        "                    raise ValueError(""Invalid BEADS curvature"")"
        "                alpha = rz/curvature"
        "                v = [s+alpha*t for s,t in zip(v,direction)]"
        "                r = [s-alpha*t for s,t in zip(r,u)]"
        "                if math.sqrt(dot(r,r))<=5e-14*norm:"
        "                    err = minus(rhs,apply(v))"
        "                    miss = math.sqrt(dot(err,err))"
        "                    if not miss<=1e-9*norm:"
        "                        size = [math.fsum(abs(mat[3*max(i,j)+abs(i-j)]*v[j])"
        "                                          for j in range(max(0,i-2),min(n,i+3))) for i in range(n)]"
        "                        if not miss<=16*2.220446049250313e-16*math.sqrt(dot(size,size)):"
        "                            raise ValueError(""Unresolved BEADS residual"")"
        "                    break"
        "                prev = rz"
        "            else:"
        "                raise ValueError(""BEADS iteration limit"")"
        "        if not signal:"
        "            v = minus(y,smooth(solve(b,d+1,minus(y,v))))"
        "        return v[pad:pad+p]"];
end

function lines = javaBeads()
    % The acceptance rule of pythonBeads and preprocessing.internal.beadsPCG.
    lines = [
        "        case ""beads"": {"
        "            int d=(int)a[0],pad=(int)a[1],n=p+2*pad;"
        "            double[] c=java.util.Arrays.copyOfRange(a,8,a.length);"
        "            double[] raw=new double[n];"
        "            for(int i=0;i<n;i++) {"
        "                int k=i-pad;"
        "                raw[i]=x[k<0?-k:(k>=p?2*p-2-k:k)];"
        "            }"
        "            double[] rhs=normal(raw,b,c,d);"
        "            for(int i=0;i<n;i++) rhs[i]-=a[5]*(1-a[4])/2;"
        "            double norm=Math.sqrt(dot(rhs,0,rhs,0,n));"
        "            double[] v=raw.clone();"
        "            for(int iteration=0;iteration<a[2];iteration++) {"
        "                double[] mat=new double[3*n];"
        "                for(int i=0;i<n;i++) mat[3*i]=a[5]*(1+a[4])/2/Math.max(Math.abs(v[i]),1e-6);"
        "                double[][] stencils={{-1,1},{1,-2,1}};"
        "                for(int order=0;order<2;order++) {"
        "                    double[] row=stencils[order];"
        "                    for(int i=0;i<=n-row.length;i++) {"
        "                        double u=dot(row,0,v,i,row.length);"
        "                        addOuter(mat,3,i,row,a[6+order]/Math.sqrt(u*u+1e-6));"
        "                    }"
        "                }"
        "                double[] l=mat.clone();"
        "                for(int i=0;i<n;i++) {"
        "                    int first=Math.max(0,i-2);"
        "                    for(int j=first;j<=i;j++) {"
        "                        int pos=3*i+i-j;"
        "                        double val=l[pos]-dot(l,pos+1,l,3*j+1,j-first);"
        "                        l[pos]=i==j?Math.sqrt(val+1):val/l[3*j];"
        "                    }"
        "                }"
        "                double[] r=rhs.clone(),direction=new double[n];"
        "                v=new double[n];"
        "                if(norm==0) break;"
        "                boolean done=false;"
        "                double prev=1;"
        "                for(int k=0;k<Math.max(64,2*n);k++) {"
        "                    double[] z=solveBand(l,3,r);"
        "                    double rz=dot(r,0,z,0,n);"
        "                    for(int i=0;i<n;i++) direction[i]=z[i]+rz/prev*direction[i];"
        "                    double[] u=applySignal(direction,b,c,d,mat);"
        "                    double curvature=dot(direction,0,u,0,n);"
        "                    if(!(curvature>0 && rz>0)) throw new IllegalArgumentException(""Invalid BEADS curvature"");"
        "                    double alpha=rz/curvature;"
        "                    for(int i=0;i<n;i++) {v[i]+=alpha*direction[i]; r[i]-=alpha*u[i];}"
        "                    if(Math.sqrt(dot(r,0,r,0,n))<=5e-14*norm) {"
        "                        double[] err=minus(rhs,applySignal(v,b,c,d,mat));"
        "                        double miss=Math.sqrt(dot(err,0,err,0,n));"
        "                        done=miss<=1e-9*norm || miss<=16*Math.ulp(1.0)*systemSize(v,mat);"
        "                        break;"
        "                    }"
        "                    prev=rz;"
        "                }"
        "                if(!done) throw new IllegalArgumentException(""BEADS convergence"");"
        "            }"
        "            if(a[3]==0) v=minus(raw,filter(solveBand(b,d+1,minus(raw,v)),c));"
        "            return java.util.Arrays.copyOfRange(v,pad,pad+p);"
        "        }"];
end

function lines = javaBandHelpers()
    lines = [
        "    private static double[] filter(double[] v,double[] f) {"
        "        int d=f.length/2, n=v.length;"
        "        double[] y=new double[n];"
        "        for(int i=0;i<n;i++) {"
        "            int lo=Math.max(0,i-d),hi=Math.min(n,i+d+1);"
        "            y[i]=dot(v,lo,f,lo-i+d,hi-lo);"
        "        }"
        "        return y;"
        "    }"
        ""
        "    private static double[] solveBand(double[] l,int width,double[] rhs) {"
        "        double[] y=rhs.clone();"
        "        int n=y.length;"
        "        for(int i=0;i<n;i++) {"
        "            for(int j=Math.max(0,i-width+1);j<i;j++) y[i]-=l[i*width+i-j]*y[j];"
        "            y[i]/=l[i*width];"
        "        }"
        "        for(int i=n-1;i>=0;i--) {"
        "            for(int j=i+1;j<Math.min(n,i+width);j++) y[i]-=l[j*width+j-i]*y[j];"
        "            y[i]/=l[i*width];"
        "        }"
        "        return y;"
        "    }"
        ""
        "    private static void addOuter(double[] mat,int width,int start,double[] row,double weight) {"
        "        for(int i=0;i<row.length;i++) for(int j=0;j<=i;j++)"
        "            mat[(start+i)*width+i-j]+=row[i]*weight*row[j];"
        "    }"
        ""
        "    private static double[] minus(double[] x,double[] y) {"
        "        double[] r=new double[x.length];"
        "        for(int i=0;i<r.length;i++) r[i]=x[i]-y[i];"
        "        return r;"
        "    }"
        ""
        "    private static double[] normal(double[] x,double[] b,double[] c,int d) {"
        "        double[] h=minus(x,filter(solveBand(b,d+1,x),c));"
        "        return minus(h,solveBand(b,d+1,filter(h,c)));"
        "    }"
        ""
        "    private static double[] applySignal(double[] x,double[] b,double[] c,int d,double[] mat) {"
        "        double[] u=normal(x,b,c,d);"
        "        for(int i=0;i<x.length;i++)"
        "            for(int j=Math.max(0,i-2);j<Math.min(x.length,i+3);j++)"
        "                u[i]+=mat[3*Math.max(i,j)+Math.abs(i-j)]*x[j];"
        "        return u;"
        "    }"
        ""
        "    private static double systemSize(double[] x,double[] mat) {"
        "        double[] u=new double[x.length];"
        "        for(int i=0;i<x.length;i++)"
        "            for(int j=Math.max(0,i-2);j<Math.min(x.length,i+3);j++)"
        "                u[i]+=Math.abs(mat[3*Math.max(i,j)+Math.abs(i-j)]*x[j]);"
        "        return Math.sqrt(dot(u,0,u,0,u.length));"
        "    }"];
end
