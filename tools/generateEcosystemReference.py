"""Generate small actual-sklearn references for MATLAB ecosystem companions."""
from pathlib import Path
import json
import numpy as np
import sklearn
from sklearn.compose import ColumnTransformer
from sklearn.decomposition import PCA
from sklearn.pipeline import FeatureUnion
from sklearn.preprocessing import MinMaxScaler, StandardScaler


def main():
    row = np.arange(1, 25, dtype=float)[:, None]
    col = np.arange(1, 7, dtype=float)[None, :]
    x = np.sin(row * col / 7) + row * col / 120 + np.cos(row / (col + 1))
    xt = x[[0, 4, 9, 15], :] * 1.3 - 0.2
    scaling_x = np.column_stack([x[:, :3], np.full(24, 3.0)])
    scaling_xt = np.column_stack([xt[:, :3], np.array([2, 3, 4, 5])])
    cases = []
    for solver in ("full", "covariance_eigh"):
        for whiten in (False, True):
            model = PCA(n_components=3, svd_solver=solver, whiten=whiten).fit(x)
            transformed = model.transform(xt)
            cases.append(dict(solver=solver, whiten=whiten,
                              components=model.components_.tolist(),
                              variance=model.explained_variance_.tolist(),
                              ratio=model.explained_variance_ratio_.tolist(),
                              noise=float(model.noise_variance_),
                              transformed=transformed.tolist(),
                              reconstructed=model.inverse_transform(transformed).tolist()))
    scaler = MinMaxScaler(feature_range=(-1, 2)).fit(scaling_x)
    clipper = MinMaxScaler(feature_range=(-1, 2), clip=True).fit(scaling_x)
    columns = ColumnTransformer([
        ("center", StandardScaler(with_std=False), [0, 2, 4]),
        ("limits", MinMaxScaler(feature_range=(-1, 1)), [1, 3]),
    ], remainder="passthrough").fit(x)
    union = FeatureUnion([
        ("standard", StandardScaler()),
        ("limits", MinMaxScaler()),
    ]).fit(x)
    payload = dict(pythonDependencies=dict(numpy=np.__version__, sklearn=sklearn.__version__),
                   X=x.tolist(), XTest=xt.tolist(), pcaCases=cases,
                   fractionCount=int(PCA(n_components=.95, svd_solver="full").fit(x).n_components_),
                   scaler=dict(X=scaling_x.tolist(), XTest=scaling_xt.tolist(),
                               transformed=scaler.transform(scaling_xt).tolist(),
                               clipped=clipper.transform(scaling_xt).tolist(),
                               dataMin=scaler.data_min_.tolist(), scale=scaler.scale_.tolist(),
                               offset=scaler.min_.tolist()),
                   columns=dict(transformed=columns.transform(xt).tolist(),
                                names=columns.get_feature_names_out().tolist()),
                   union=dict(transformed=union.transform(xt).tolist(),
                              names=union.get_feature_names_out().tolist()))
    destination = Path(__file__).resolve().parents[1] / "tests/fixtures/ecosystem_reference.json"
    destination.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {destination.name}: 4 PCA modes, column scaling and two branch composites")


if __name__ == "__main__":
    main()
