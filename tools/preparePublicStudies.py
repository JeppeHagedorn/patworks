"""Build native study resources from the recorded public/user-provided data.

Developer-only conversion: NumPy/SciPy are not runtime dependencies.
Source archives and verification records live in artifacts/migration_r2026b.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import numpy as np
from scipy.io import loadmat, savemat

ROOT = Path(__file__).resolve().parents[1]
ARTIFACTS = ROOT / "artifacts/migration_r2026b"
REFERENCE = ARTIFACTS / "reference"
OUTPUT = ROOT / "+patworks/+datasets/data/studies"


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path: Path) -> dict:
    return {key: value for key, value in loadmat(path, simplify_cells=True).items()
            if not key.startswith("__")}


def cells(values, column=False):
    return np.asarray([str(value) for value in np.asarray(values).reshape(-1)],
                      dtype=object).reshape((-1, 1) if column else (1, -1))


def normalize(study: dict) -> dict:
    if "Y" in study:
        study["y"] = study.pop("Y")
    for field in ("y", "yTest", "OriginalRows", "ClassValues"):
        if field in study:
            study[field] = np.asarray(study[field], dtype=np.float64).reshape(-1, 1)
    if "XAxis" in study:
        study["XAxis"] = np.asarray(study["XAxis"], dtype=np.float64).reshape(1, -1)
    for field in ("SampleIDs", "ClassNames"):
        if field in study:
            study[field] = cells(study[field], column=True)
    for field in ("FeatureNames", "ResponseNames", "ResponseUnits", "ModeNames", "AxisUnits"):
        if field in study:
            study[field] = cells(study[field])
    if "Axes" in study:
        axes = np.empty((1, 3), dtype=object)
        for index, axis in enumerate(study["Axes"]):
            axes[0, index] = np.asarray(axis, dtype=np.float64).reshape(1, -1)
        study["Axes"] = axes
    return study


def build():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    beer_proof = json.loads((REFERENCE / "beer_public_proof.json").read_text(encoding="utf-8"))
    multi_proof = json.loads((REFERENCE / "provenance.json").read_text(encoding="utf-8"))
    iris_proof = json.loads((REFERENCE / "iris_provenance.json").read_text(encoding="utf-8"))
    beer = read(REFERENCE / "beer_nirbeer_public.mat")
    iris_lines = [line.split(",") for line in (REFERENCE / "bezdekIris.data").read_text().splitlines()
                  if line.strip()]
    iris_x = np.asarray([[float(value) for value in line[:4]] for line in iris_lines])
    iris_y = [{"Iris-setosa": 1, "Iris-versicolor": 2, "Iris-virginica": 3}[line[4]]
              for line in iris_lines]
    records = [
        dict(Name="beer", Task="regression", Authors=["Lars Nørgaard", "University of Copenhagen Chemometrics (formerly KVL)", "Carlsberg A/S"],
             Description="Visual/near-infrared beer spectra and original extract concentration; original public iToolbox numeric data.",
             SplitDescription="Original public 40/20 calibration/test sets in supplied order; systematic test selection in extract-sorted data.",
             SourceURL=beer_proof["DownloadPage"], DownloadURL=beer_proof["DownloadURL"],
             SourceSHA256=beer_proof["PublicMAT"]["SHA256"], PublicDownloadVerified=True,
             Citation="L. Nørgaard, A. Saudland, J. Wagner, J. P. Nielsen, L. Munck and S. B. Engelsen (2000). Interval Partial Least-Squares Regression (iPLS): A Comparative Chemometric Study with an Example from Near-Infrared Spectroscopy. Applied Spectroscopy 54(3), 413-419. https://doi.org/10.1366/0003702001949500",
             Terms="Public-use/as-is author distribution; retain author credits and citation. Original README accompanies the dataset notice.",
             Selection="No signal or response changes; preserve supplied calibration/test ordering.",
             Data=dict(X=beer["Xcal"], y=beer["ycal"], XTest=beer["Xtest"], yTest=beer["ytest"],
                       XAxis=beer["xaxis"], XAxisUnits="nm", ResponseNames=["original extract"], ResponseUnits=["% Plato"])),
        dict(Name="iris", Task="classification", Authors=iris_proof["Authors"],
             Description="Anderson/Fisher Iris measurements, corrected Bezdek version from the UCI archive.",
             SplitDescription="All 150 observations; construct a holdout before tuning.",
             SourceURL=iris_proof["SourcePage"], DownloadURL=iris_proof["SourceURL"],
             SourceSHA256=next(item["SHA256"] for item in iris_proof["Comparisons"] if item["Member"] == "bezdekIris.data"),
             PublicDownloadVerified=True, Citation=iris_proof["Citation"],
             Terms="Creative Commons Attribution 4.0 International; https://creativecommons.org/licenses/by/4.0/",
             Selection="Numeric MAT conversion of bezdekIris.data, preserving all rows and cm measurements; no numeric changes.",
             Data=dict(X=iris_x, y=iris_y, XAxis=np.arange(4), ClassValues=[1, 2, 3],
                       ClassNames=["setosa", "versicolor", "virginica"],
                       FeatureNames=["Sepal Length", "Sepal Width", "Petal Length", "Petal Width"],
                       FeatureUnits=cells(["cm"] * 4), OriginalRows=np.arange(1, 151), SampleIDs=cells(np.arange(1, 151), True))),
    ]
    for item in multi_proof["Datasets"]:
        name = item["Name"]
        records.append(dict(Name=name, Task="multiway" if name == "dorrit" else "regression",
                            Authors=(["Dorrit Baunsgaard", "Rasmus Bro", "University of Copenhagen Chemometrics"]
                                     if name == "dorrit" else ["Cargill", "Mike Blackburn", "Eigenvector Research"]),
                            Description=("Fluorescence EEM mixtures using the public archive's documented included samples and channels."
                                         if name == "dorrit" else "Aligned corn near-infrared spectra from m5, mp5 and mp6 with four reference responses."),
                            SplitDescription=("23 included samples in original order; split on sample mode before fitting."
                                              if name == "dorrit" else "80 aligned samples across three instruments; create disjoint calibration, standards and test sets."),
                            SourceURL=item["SourcePage"], DownloadURL=item["DownloadURL"],
                            SourceSHA256=item["OriginalMatSHA256"], PublicDownloadVerified=True,
                            Citation=item.get("Citation", item["Credit"]), Terms=item["Terms"],
                            Selection=item["Normalization"], Data=read(REFERENCE / f"{name}_normalized.mat")))
    output_records = []
    for record in records:
        study = normalize(record.pop("Data"))
        if record['Name']=="corn":
            study['XAxisUnits']="nm"
        file = OUTPUT / f"{record['Name']}.mat"
        savemat(file, {"study": study}, do_compression=True, oned_as="row")
        record["File"] = file.name
        record["SHA256"] = digest(file)
        record["Bytes"] = file.stat().st_size
        record["Conversion"] = "Plain numeric/cell/struct MAT v5; no external class or executable source included."
        output_records.append(record)
    catalog = dict(SchemaVersion=1, PreparedDate="2026-11-15", Studies=output_records)
    (OUTPUT / "catalog.json").write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    notices = ROOT / "third_party"
    for original, copied in (("beer_iToolbox_readme.html", "BEER_PUBLIC_README.html.txt"),
                             ("dorrit_primary_README.html", "DORRIT_PUBLIC_README.html.txt")):
        (notices / copied).write_bytes((REFERENCE / original).read_bytes())
    information = read(REFERENCE / "corn_primary.mat")["information"]
    (notices / "CORN_PUBLIC_INFORMATION.txt").write_text("\n".join(str(line).rstrip() for line in information) + "\n", encoding="utf-8")
    print(json.dumps({"Prepared": len(records), "ResourceFolder": str(OUTPUT),
                      "Files": [{"Name": item["Name"], "SHA256": item["SHA256"], "Bytes": item["Bytes"]}
                                for item in output_records]}, indent=2))


if __name__ == "__main__":
    build()
