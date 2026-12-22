function [python,java] = bundleVerifier(info)
    % Only fixed operation names, numeric constants and internal case IDs
    % enter the programs. Read all user-supplied values as data.
    cases = info.Checks;
    calls = compose("verify(""%s"", %d, ""%s"")", ...
        string({cases.File})', [cases.Rows]', string({cases.Rejection})');
    meta = "";
    declaration = "";
    if ~isempty(info.RequiredMetadata)
        meta = ", metadata";
        declaration = "Calibration.Metadata metadata = new Calibration.Metadata(" + ...
            "names, axis, axisUnits == null ? null : axisUnits[0], units);";
    end
    % A rejected row must be rejected by every operation, not only the main one.
    pyOthers = "lambda: model.@OP@_many([row]@META@)";
    javaOthers = "() -> Calibration.@OP@Many(new double[][]{row}@META@)";
    if ~isempty(info.Domain)
        pyOthers = pyOthers+", lambda: model.assess(row@META@)";
        javaOthers = javaOthers+", () -> Calibration.assess(row@META@)";
    end
    if info.Operation=="decision"
        pyOthers = pyOthers+", lambda: model.classify(row@META@)";
        javaOthers = javaOthers+", () -> Calibration.classify(row@META@)";
    end
    count = info.NumOutputs;
    p = "";
    j = "";
    if ~isempty(info.Domain)
        count = count+numel(info.VerificationColumns);
        p = join(pythonChecks(),newline);
        j = join(javaChecks(),newline);
    end
    pyRule = "";
    javaRule = "";
    if ~isempty(info.Domain)
        % The source must carry the limit rule it was exported with. The
        % programs hold it themselves; they do not read manifest.json.
        confidence = compose("%.17g",info.Domain.Confidence);
        pyRule = join([
            "    if model.LIMIT_METHOD != '"+info.Domain.LimitMethod+"' or model.CONFIDENCE != "+confidence+":"
            "        raise ValueError('Limit rule differs from the exported one')"],newline)+newline;
        javaRule = join([
            "        if (!"""+info.Domain.LimitMethod+""".equals(Calibration.LIMIT_METHOD) || Calibration.CONFIDENCE != "+confidence+")"
            "            throw new IllegalStateException(""Limit rule differs from the exported one"");"],newline)+newline;
    end
    if info.Operation=="decision"
        p = join([
            "            scores = values[P:]"
            "            best = max(range(len(scores)), key=scores.__getitem__)"
            "            if model.classify(row@META@) != model.CLASS_NAMES[best]:"
            "                raise ValueError('Class winner differs from MATLAB')"],newline);
        j = join([
            "                int best = 0;"
            "                for (int k=1; k<Q; k++) if (values[P+k]>values[P+best]) best=k;"
            "                if (!Calibration.classify(row@META@).equals(Calibration.className(best)))"
            "                    throw new IllegalStateException(where + "" class differs from MATLAB"");"],newline);
    end
    % NaN inputs are check data only after a leading imputer.
    gaps = isfield(info,'MissingInputs') && info.MissingInputs;
    pyGaps = "False";
    javaGaps = "false";
    if gaps
        pyGaps = "True";
        javaGaps = "true";
    end
    tokens = ["@P@", "@Q@", "@ABS@", "@REL@", "@OP@", "@META@", "@PYGAPS@", "@JGAPS@"];
    values = [string(info.NumFeaturesIn), string(count), ...
        compose("%.17g",info.AbsTol), compose("%.17g",info.RelTol), info.Operation, meta, ...
        pyGaps, javaGaps];
    python = replace(join(pythonTemplate(),newline),["@EXTRA@","@OTHERS@"],[p,pyOthers]);
    java = replace(join(javaTemplate(),newline),["@EXTRA@","@OTHERS@"],[j,javaOthers]);
    python = replace(python,tokens,values);
    java = replace(java,tokens,values);
    python = replace(python,"@CHECKS@",pyRule+join("    "+calls,newline));
    java = replace(java,"@CHECKS@",javaRule+join("        "+calls+";",newline));
    java = replace(java,"@DECLARE@",declaration);
end

function lines = pythonTemplate()
    lines = [
        """""""Check this local PATworks export against MATLAB. No installed packages required."""""""
        "import importlib.util"
        "import math"
        "from pathlib import Path"
        ""
        "HERE = Path(__file__).resolve().parent"
        "spec = importlib.util.spec_from_file_location(""Calibration"", HERE / ""Calibration.py"")"
        "model = importlib.util.module_from_spec(spec)"
        "spec.loader.exec_module(model)"
        "P, Q = @P@, @Q@"
        "ABS, REL = @ABS@, @REL@"
        "GAPS = @PYGAPS@"
        ""
        ""
        "def verify(file, count, rejection):"
        "    lines = (HERE / file).read_text(encoding=""utf-8"").splitlines()"
        "    if len(lines) != 4 + count:"
        "        raise ValueError(f""{file} expected {count} check rows"")"
        "    metadata = {}"
        "    for key, line in zip((""FeatureNames"", ""XAxis"", ""XAxisUnits"", ""FeatureUnits""), lines):"
        "        label, *values = line.split(""\t"")"
        "        if key != label:"
        "            raise ValueError(f""{file} expected {key}"")"
        "        if values:"
        "            if key == ""XAxis"":"
        "                metadata[key] = [float(v) for v in values]"
        "            else:"
        "                decoded = [bytes.fromhex(v).decode(""utf-8"") for v in values]"
        "                metadata[key] = decoded[0] if key == ""XAxisUnits"" else decoded"
        "    largest = 0.0"
        "    for i, line in enumerate(lines[4:], 1):"
        "        values = [float(v) for v in line.split(""\t"")]"
        "        if len(values) != P + (0 if rejection else Q) or not all(map(math.isfinite, values[P:])) \"
        "                or not all(math.isfinite(v) or (GAPS and (math.isnan(v) or rejection)) for v in values[:P]):"
        "            raise ValueError(f""{file} invalid check row {i}"")"
        "        row = values[:P]"
        "        try:"
        "            actual = model.@OP@(row@META@)"
        "@EXTRA@"
        "        except ValueError as exc:"
        "            if rejection and str(exc).split("":"")[0] == rejection:"
        "                for other in (@OTHERS@,):"
        "                    try:"
        "                        other()"
        "                    except ValueError as again:"
        "                        if str(again).split("":"")[0] == rejection:"
        "                            continue"
        "                        raise"
        "                    raise ValueError(f""{file} row {i} was accepted by another operation"")"
        "                continue"
        "            raise ValueError(f""{file} row {i} unexpectedly rejected: {exc}"") from exc"
        "        if rejection:"
        "            raise ValueError(f""{file} row {i} should have failed with {rejection}"")"
        "        if len(actual) != Q:"
        "            raise ValueError(f""{file} row {i} expected {Q} outputs"")"
        "        for j, (got, expected) in enumerate(zip(actual, values[P:]), 1):"
        "            delta = abs(got - expected)"
        "            limit = ABS + REL * abs(expected)"
        "            if not math.isfinite(got) or not math.isfinite(delta) or delta > limit:"
        "                raise ValueError(f""{file} row {i} output {j}: MATLAB {expected:.17g}, """
        "                                 f""Python {got:.17g}, absolute error {delta:.5g}, limit {limit:.5g}"")"
        "            largest = max(largest, delta)"
        "    result = f""rejected with {rejection}"" if rejection else f""max absolute error {largest:.6g}"""
        "    print(f""PASS {file} ({count} rows) {result}"")"
        ""
        ""
        "if __name__ == ""__main__"":"
        "@CHECKS@"];
end

function lines = javaTemplate()
    lines = [
        "import java.nio.charset.StandardCharsets;"
        "import java.nio.file.Files;"
        "import java.nio.file.Paths;"
        "import java.util.Arrays;"
        "import java.util.List;"
        ""
        "public final class Verify {"
        "    private static final int P = @P@, Q = @Q@;"
        "    private static final double ABS = @ABS@, REL = @REL@;"
        "    private static final boolean GAPS = @JGAPS@;"
        ""
        "    private static String[] fields(String line, String key) {"
        "        String[] parts = line.split(""\t"", -1);"
        "        if (!key.equals(parts[0])) throw new IllegalArgumentException(""Expected "" + key);"
        "        return Arrays.copyOfRange(parts, 1, parts.length);"
        "    }"
        ""
        "    private static String[] labels(String[] values) {"
        "        if (values.length == 0) return null;"
        "        for (int j = 0; j < values.length; j++) {"
        "            String word = values[j];"
        "            if (word.length() % 2 != 0) throw new IllegalArgumentException(""Invalid label"");"
        "            byte[] raw = new byte[word.length()/2];"
        "            for (int i = 0; i < raw.length; i++)"
        "                raw[i] = (byte)Integer.parseInt(word.substring(i*2, i*2+2), 16);"
        "            values[j] = new String(raw, StandardCharsets.UTF_8);"
        "        }"
        "        return values;"
        "    }"
        ""
        "    private static double[] numbers(String[] values) {"
        "        return numbers(values, 0, false);"
        "    }"
        ""
        "    private static double[] numbers(String[] values, int gaps, boolean infinite) {"
        "        if (values.length == 0) return null;"
        "        double[] result = new double[values.length];"
        "        for (int j = 0; j < result.length; j++) {"
        "            result[j] = Double.parseDouble(values[j]);"
        "            if (!Double.isFinite(result[j]) && !(j < gaps && (infinite || Double.isNaN(result[j]))))"
        "                throw new IllegalArgumentException(""Nonfinite check data"");"
        "        }"
        "        return result;"
        "    }"
        ""
        "    private static void verify(String file, int count, String rejection) throws Exception {"
        "        List<String> lines = Files.readAllLines(Paths.get(file), StandardCharsets.UTF_8);"
        "        if (lines.size() != count + 4)"
        "            throw new IllegalArgumentException(file + "" expected "" + count + "" check rows"");"
        "        String[] names = labels(fields(lines.get(0), ""FeatureNames""));"
        "        double[] axis = numbers(fields(lines.get(1), ""XAxis""));"
        "        String[] axisUnits = labels(fields(lines.get(2), ""XAxisUnits""));"
        "        String[] units = labels(fields(lines.get(3), ""FeatureUnits""));"
        "        @DECLARE@"
        "        double largest = 0;"
        "        for (int i = 1; i <= count; i++) {"
        "            double[] values = numbers(lines.get(i+3).split(""\t"", -1), GAPS ? P : 0, !rejection.isEmpty());"
        "            String where = file + "" row "" + i;"
        "            if (values.length != P + (rejection.isEmpty() ? Q : 0))"
        "                throw new IllegalArgumentException(where + "" invalid check row"");"
        "            double[] row = Arrays.copyOf(values, P);"
        "            double[] actual;"
        "            try {"
        "                actual = Calibration.@OP@(row@META@);"
        "@EXTRA@"
        "            } catch (IllegalArgumentException ex) {"
        "                if (!rejection.isEmpty() && rejection.equals(ex.getMessage().split("":"")[0])) {"
        "                    for (Runnable other : new Runnable[]{@OTHERS@}) {"
        "                        try {"
        "                            other.run();"
        "                        } catch (IllegalArgumentException again) {"
        "                            if (rejection.equals(again.getMessage().split("":"")[0])) continue;"
        "                            throw again;"
        "                        }"
        "                        throw new IllegalStateException(where + "" was accepted by another operation"");"
        "                    }"
        "                    continue;"
        "                }"
        "                throw new IllegalArgumentException(where + "" unexpectedly rejected"", ex);"
        "            }"
        "            if (!rejection.isEmpty())"
        "                throw new IllegalStateException(where + "" should have failed with "" + rejection);"
        "            if (actual.length != Q) throw new IllegalStateException(where + "" wrong output count"");"
        "            for (int j = 0; j < Q; j++) {"
        "                double expected = values[P+j];"
        "                double delta = Math.abs(actual[j] - expected);"
        "                double limit = ABS + REL * Math.abs(expected);"
        "                if (!Double.isFinite(delta) || delta > limit)"
        "                    throw new IllegalStateException(where + "" output "" + (j+1) + "": MATLAB "" + expected"
        "                        + "", Java "" + actual[j] + "", absolute error "" + delta + "", limit "" + limit);"
        "                largest = Math.max(largest, delta);"
        "            }"
        "        }"
        "        String result = rejection.isEmpty() ? ""max absolute error "" + largest : ""rejected with "" + rejection;"
        "        System.out.println(""PASS "" + file + "" ("" + count + "" rows) "" + result);"
        "    }"
        ""
        "    public static void main(String[] args) throws Exception {"
        "@CHECKS@"
        "    }"
        "}"];
end

function lines = pythonChecks()
    lines = [
        "            d = model.assess(row@META@)"
        "            if actual != d[""output""]:"
        "                raise ValueError(""assessment output differs from direct operation"")"
        "            actual = actual + [d[k] for k in (""t2"", ""q"", ""leverage"", ""t2_limit"", ""q_limit"","
        "                ""leverage_limit"", ""t2_flag"", ""q_flag"", ""leverage_flag"", ""outside_domain"")]"];
end

function lines = javaChecks()
    lines = [
        "                Calibration.Assessment d = Calibration.assess(row@META@);"
        "                if (!Arrays.equals(actual, d.output))"
        "                    throw new IllegalStateException(""Assessment differs from direct operation"");"
        "                double[] extra = {d.t2, d.q, d.leverage, d.t2Limit, d.qLimit, d.leverageLimit,"
        "                    d.t2Flag ? 1 : 0, d.qFlag ? 1 : 0, d.leverageFlag ? 1 : 0, d.outsideDomain ? 1 : 0};"
        "                int width = actual.length;"
        "                actual = Arrays.copyOf(actual, width+extra.length);"
        "                System.arraycopy(extra, 0, actual, width, extra.length);"];
end
