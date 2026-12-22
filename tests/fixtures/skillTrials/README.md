# Small-model trial of the usage skill

Each `<task>.txt` is a MATLAB script that a small model (Claude Haiku) wrote
for one task of `tasks.json`, reading only `skills/patworks-matlab`
(`python3 tools/runSkillTrial.py`). `trial.json` records what it read.
`tests/SkillTrialScriptsTest.m` runs the scripts in CI. Requests under `routingOnly` in `tasks.json` have no
script yet; only the routing rule of `SkillExamplesTest` checks them (`notModules` lists modules whose router row must match less well). Scripts are never
edited by hand: when one fails, correct the skill and regenerate it.

## Log

| Round | Skill state | Result |
| --- | --- | --- |
| 1 | Router matched several rows per task | 12 scripts written; 4 to 9 skill files read per task (20 to 38 thousand characters). Not executed. |
| 2 | One module per task, template in the router | 17 scripts; median 14.9 thousand characters read. First execution in CI: 13 of 16 checked tasks passed; the transfer probe ran but its transfer step was an identity. |
| 3 | Text joining rule, lab-join example made runnable, transfer example added | The 3 failed tasks and the probe regenerated (the report task twice). |
| 4 | `apps` module (Data and Preprocessing windows) routed from the router | New task `appsHeadless`, written twice: the first read `preprocessing` as well (14.9 thousand characters), the second only the router and `apps` (10.8 thousand). Both drove the windows hidden and called no `pick`; both commented the cut range as kept rather than removed (the calls are right). |
| 5 | `exporting` module | Five export requests answered by reading only, no scripts stored and nothing executed. No call used a name that does not exist, but the Java call, the `assess` keys and the PCA recipe were guessed or left out. `exporting` now shows them. |

## What the failures changed in the skill

| Task | Failure | Change |
| --- | --- | --- |
| `handover`, `importToReport` | `sprintf(["a " "b"], ...)`: "Invalid format" | Router and reporting module say to join text with `+`; the report example builds its `Notes` that way |
| `joinLabResults` | `readTable(..., ResponseUnits="%")` on a file without a response column | The lab-join example now runs in CI and says to read the spectra without response options |
| `transferProbe` | `fit(pds, primary, secondary)`: only a warning, the step did nothing | `advanced.md` shows the call with `Metadata=struct('XSource', ...)` |
| `releaseDecision` (context) | Opened `scripts/patworksRecipe.m` (26 thousand characters) | Router says not to open the `scripts` folder |
