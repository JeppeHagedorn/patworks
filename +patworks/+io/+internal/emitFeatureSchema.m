function lines = emitFeatureSchema(step,operation,language)
    % Serialize only the fitted column identity, with labels encoded as UTF-8
    % bytes. Quotes, control characters and source fragments remain data.
    schema = step.Schema;
    tol = compose("%.17g",step.AxisTolerance);
    reorder = step.Alignment=="reorder";
    names = labels(schema,'FeatureNames',language);
    units = labels(schema,'FeatureUnits',language);
    axisUnit = labels(schema,'XAxisUnits',language);
    if isfield(schema,'XAxisUnits')
        axisUnit = axisUnit+"[0]";
    end
    if language=="Python"
        axis = "None";
        if isfield(schema,'XAxis')
            axis = "["+join(compose("%.17g",schema.XAxis(:)),", ")+"]";
        end
        flags = ["False","True"];
        lines = [""
            "_NAMES = "+names
            "_AXIS = "+axis
            "_AXIS_UNIT = "+axisUnit
            "_UNITS = "+units
            "_TOL = "+tol
            "_REORDER = "+flags(1+reorder)
            ""
            replace(pythonSchema(),"OPERATION",operation)];
    else
        axis = "null";
        if isfield(schema,'XAxis')
            a = schema.XAxis(:);
            v = compose("%.17g",a);
            parts = strings(ceil(numel(a)/512),1);
            for k=1:numel(parts)
                span = 512*(k-1)+1:min(512*k,numel(a));
                parts(k) = """"+join(v(span),",")+"""";
            end
            axis = "numbers("+numel(a)+","+join(parts,","+newline)+")";
        end
        flags = ["false","true"];
        lines = [""
            "    private static final String[] NAMES = "+names+";"
            "    private static final double[] AXIS = "+axis+";"
            "    private static final String AXIS_UNIT = "+axisUnit+";"
            "    private static final String[] UNITS = "+units+";"
            "    private static final double TOL = "+tol+";"
            "    private static final boolean REORDER = "+flags(1+reorder)+";"
            ""
            replace(javaSchema(),"OPERATION",operation)];
    end
end

function expr = labels(schema,key,language)
    if ~isfield(schema,key)
        expr = "None";
        if language=="Java"
            expr = "null";
        end
        return
    end
    values = schema.(key);
    pieces = strings(numel(values),1);
    for k=1:numel(values)
        pieces(k) = string(sprintf('%02x',unicode2native(char(values(k)),'UTF-8')));
    end
    encoded = char(join(pieces,","));
    parts = strings(ceil(numel(encoded)/16000),1);
    for k=1:numel(parts)
        span = 16000*(k-1)+1:min(16000*k,numel(encoded));
        parts(k) = """"+string(encoded(span))+"""";
    end
    if language=="Python"
        expr = "[bytes.fromhex(v).decode('utf-8') for v in ("+join(parts,newline)+").split(',')]";
    else
        expr = "labels("+join(parts,","+newline)+")";
    end
end

function lines = pythonSchema()
    lines = [
        "def _vector(meta, key, required, repeat=False):"
        "    data = meta.get(key)"
        "    if data is None:"
        "        if required:"
        "            raise ValueError(""MissingFeatureMetadata: "" + key)"
        "        return None"
        "    if isinstance(data, str):"
        "        data = [data]"
        "    values = list(data)"
        "    if repeat and len(values) == 1:"
        "        values *= N_FEATURES"
        "    if len(values) != N_FEATURES:"
        "        raise ValueError(""Expected one "" + key + "" per channel"")"
        "    return values"
        ""
        ""
        "def _feature_order(metadata):"
        "    if not isinstance(metadata, dict):"
        "        raise ValueError(""MissingFeatureMetadata: expected a dictionary"")"
        "    labels = _vector(metadata, ""FeatureNames"", _NAMES is not None)"
        "    axis = _vector(metadata, ""XAxis"", _AXIS is not None)"
        "    units = _vector(metadata, ""FeatureUnits"", _UNITS is not None, repeat=True)"
        "    axis_unit = metadata.get(""XAxisUnits"")"
        "    if _AXIS_UNIT is not None and axis_unit is None:"
        "        raise ValueError(""MissingFeatureMetadata: XAxisUnits"")"
        "    if labels is not None:"
        "        if any(not isinstance(s, str) or not s for s in labels):"
        "            raise ValueError(""FeatureIdentity"")"
        "        if len(set(labels)) != N_FEATURES:"
        "            raise ValueError(""DuplicateFeatures"")"
        "    if axis is not None:"
        "        if any(isinstance(v, bool) or not isinstance(v, Real) or not math.isfinite(v) for v in axis):"
        "            raise ValueError(""FeatureAxis"")"
        "        axis = [float(v) for v in axis]"
        "        incoming = sorted(range(N_FEATURES), key=axis.__getitem__)"
        "        if any(axis[j]-axis[i] <= 2*_TOL for i,j in zip(incoming, incoming[1:])):"
        "            raise ValueError(""FeatureAxis: ambiguous coordinates"")"
        "    if units is not None and any(not isinstance(u, str) or not u for u in units):"
        "        raise ValueError(""FeatureUnits"")"
        "    if axis_unit is not None and (not isinstance(axis_unit, str) or not axis_unit):"
        "        raise ValueError(""FeatureUnits"")"
        "    original = list(range(N_FEATURES))"
        "    order = original.copy()"
        "    if _NAMES is not None:"
        "        index = {name: i for i, name in enumerate(labels)}"
        "        if any(name not in index for name in _NAMES):"
        "            raise ValueError(""FeatureIdentity"")"
        "        order = [index[name] for name in _NAMES]"
        "    elif _REORDER:"
        "        for i,j in zip(sorted(original, key=_AXIS.__getitem__), incoming):"
        "            order[i] = j"
        "    if not _REORDER and order != original:"
        "        raise ValueError(""FeatureOrder"")"
        "    if _AXIS is not None and any(abs(axis[j]-_AXIS[i]) > _TOL for i,j in enumerate(order)):"
        "        raise ValueError(""FeatureAxis"")"
        "    if _AXIS_UNIT is not None and _AXIS_UNIT != axis_unit:"
        "        raise ValueError(""FeatureUnits"")"
        "    if _UNITS is not None and any(units[j] != _UNITS[i] for i,j in enumerate(order)):"
        "        raise ValueError(""FeatureUnits"")"
        "    return order"
        ""
        ""
        "def _align(row, order):"
        "    values = list(row)"
        "    if len(values) != N_FEATURES:"
        "        raise ValueError(f""Expected {N_FEATURES} input columns"")"
        "    return [values[i] for i in order]"
        ""
        ""
        "def OPERATION(row, metadata):"
        "    return _ordered(_align(row, _feature_order(metadata)))"
        ""
        ""
        "def OPERATION_many(rows, metadata):"
        "    order = _feature_order(metadata)"
        "    return [_ordered(_align(row, order)) for row in rows]"];
end

function lines = javaSchema()
    lines = [
        "    public static final class Metadata {"
        "        private final String[] names, units;"
        "        private final double[] axis;"
        "        private final String axisUnit;"
        ""
        "        public Metadata(String[] featureNames, double[] xAxis, String xAxisUnits, String[] featureUnits) {"
        "            names = featureNames == null ? null : featureNames.clone();"
        "            axis = xAxis == null ? null : xAxis.clone();"
        "            axisUnit = xAxisUnits;"
        "            units = featureUnits == null ? null : featureUnits.clone();"
        "        }"
        "    }"
        ""
        "    private static String[] labels(String... pieces) {"
        "        String[] parts = String.join("""", pieces).split("","", -1);"
        "        for (int i=0; i<parts.length; i++) {"
        "            byte[] data = new byte[parts[i].length() / 2];"
        "            for (int j=0; j<data.length; j++)"
        "                data[j] = (byte)Integer.parseInt(parts[i].substring(2*j, 2*j+2), 16);"
        "            parts[i] = new String(data, java.nio.charset.StandardCharsets.UTF_8);"
        "        }"
        "        return parts;"
        "    }"
        ""
        "    private static Integer[] sortedIndices(double[] axis) {"
        "        Integer[] order = new Integer[axis.length];"
        "        for (int i=0; i<axis.length; i++) order[i]=i;"
        "        java.util.Arrays.sort(order, (i,j) -> Double.compare(axis[i],axis[j]));"
        "        return order;"
        "    }"
        ""
        "    private static int[] featureOrder(Metadata m) {"
        "        if (m == null || (NAMES != null && m.names == null) ||"
        "            (AXIS != null && m.axis == null) || (AXIS_UNIT != null && m.axisUnit == null) ||"
        "            (UNITS != null && m.units == null))"
        "            throw new IllegalArgumentException(""MissingFeatureMetadata"");"
        "        int[] order = new int[N_FEATURES];"
        "        for (int i=0; i<N_FEATURES; i++) order[i]=i;"
        "        java.util.Map<String,Integer> index = new java.util.HashMap<>();"
        "        if (m.names != null) {"
        "            if (m.names.length != N_FEATURES) throw new IllegalArgumentException(""FeatureIdentity"");"
        "            for (int j=0; j<N_FEATURES; j++) {"
        "                String s = m.names[j];"
        "                if (s == null || s.isEmpty()) throw new IllegalArgumentException(""FeatureIdentity"");"
        "                if (index.put(s, j) != null) throw new IllegalArgumentException(""DuplicateFeatures"");"
        "            }"
        "        }"
        "        Integer[] incoming = null;"
        "        if (m.axis != null) {"
        "            if (m.axis.length != N_FEATURES) throw new IllegalArgumentException(""FeatureAxis"");"
        "            for (double v : m.axis) if (!Double.isFinite(v)) throw new IllegalArgumentException(""FeatureAxis"");"
        "            incoming = sortedIndices(m.axis);"
        "            for (int i=1; i<N_FEATURES; i++)"
        "                if (m.axis[incoming[i]]-m.axis[incoming[i-1]] <= 2*TOL)"
        "                    throw new IllegalArgumentException(""FeatureAxis: ambiguous coordinates"");"
        "        }"
        "        if (m.axisUnit != null && m.axisUnit.isEmpty()) throw new IllegalArgumentException(""FeatureUnits"");"
        "        if (m.units != null) {"
        "            if (m.units.length != 1 && m.units.length != N_FEATURES)"
        "                throw new IllegalArgumentException(""FeatureUnits"");"
        "            for (String u : m.units)"
        "                if (u == null || u.isEmpty()) throw new IllegalArgumentException(""FeatureUnits"");"
        "        }"
        "        if (NAMES != null) {"
        "            for (int i=0; i<N_FEATURES; i++) {"
        "                Integer at = index.get(NAMES[i]);"
        "                if (at == null) throw new IllegalArgumentException(""FeatureIdentity"");"
        "                order[i] = at;"
        "            }"
        "        } else if (REORDER) {"
        "            Integer[] reference = sortedIndices(AXIS);"
        "            for (int i=0; i<N_FEATURES; i++) order[reference[i]] = incoming[i];"
        "        }"
        "        for (int i=0; i<N_FEATURES; i++)"
        "            if (!REORDER && order[i]!=i) throw new IllegalArgumentException(""FeatureOrder"");"
        "        for (int i=0; i<N_FEATURES; i++)"
        "            if (AXIS != null && Math.abs(m.axis[order[i]]-AXIS[i])>TOL)"
        "                throw new IllegalArgumentException(""FeatureAxis"");"
        "        if (AXIS_UNIT != null && !AXIS_UNIT.equals(m.axisUnit))"
        "            throw new IllegalArgumentException(""FeatureUnits"");"
        "        for (int i=0; i<N_FEATURES; i++)"
        "            if (UNITS != null && !UNITS[i].equals(m.units[m.units.length == 1 ? 0 : order[i]]))"
        "                throw new IllegalArgumentException(""FeatureUnits"");"
        "        return order;"
        "    }"
        ""
        "    private static double[] align(double[] row, int[] order) {"
        "        if (row == null || row.length != N_FEATURES) throw new IllegalArgumentException(""Feature count"");"
        "        double[] x = new double[N_FEATURES];"
        "        for (int i=0; i<N_FEATURES; i++) x[i] = row[order[i]];"
        "        return x;"
        "    }"
        ""
        "    public static double[] OPERATION(double[] row, Metadata metadata) {"
        "        return ordered(align(row,featureOrder(metadata)));"
        "    }"
        ""
        "    public static double[][] OPERATIONMany(double[][] rows, Metadata metadata) {"
        "        int[] order = featureOrder(metadata);"
        "        double[][] out = new double[rows.length][];"
        "        for (int i=0; i<rows.length; i++) out[i] = ordered(align(rows[i],order));"
        "        return out;"
        "    }"];
end
